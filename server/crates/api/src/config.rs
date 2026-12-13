use crate::auth::identity::{ProviderSettings, WebClients};
use axum::http::HeaderValue;
use domain::{
    calendar::{Calendar, Hours},
    identity::Secret,
};
use jiff::civil::{Date, Time};
use std::{fmt, path::PathBuf, str::FromStr};

const DEFAULT_PORT: u16 = 3000;
const DEFAULT_BACKOFFICE_PORT: u16 = 3001;
const DEFAULT_PUBLIC_DIR: &str = "/srv/public";

/// Text that must never reach a log.
#[derive(Clone, PartialEq, Eq)]
pub struct HiddenText(String);

impl HiddenText {
    #[must_use]
    pub const fn new(text: String) -> Self {
        Self(text)
    }

    #[must_use]
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl fmt::Debug for HiddenText {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str("HiddenText(hidden)")
    }
}

/// The server configuration, read once at startup.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Config {
    pub database_url: String,
    pub port: u16,
    pub backoffice_port: u16,
    pub public_dir: PathBuf,
    pub calendar: Calendar,
    pub voter_secret: Secret,
    pub session_secret: Secret,
    pub google: ProviderSettings,
    pub apple: ProviderSettings,
    /// The clients of the voting page and of the deletion page. The one of
    /// Google is also one of `google.audiences`.
    pub web_clients: WebClients,
    /// The host of the website, which its Turnstile tickets must name.
    pub web_host: String,
    /// The website as a browser names it when its page calls this server.
    pub web_origin: HeaderValue,
    pub turnstile_secret: HiddenText,
    pub apple_app_id: String,
    pub android_package: String,
    pub play_service_email: String,
    pub play_service_key: HiddenText,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, thiserror::Error)]
pub enum ConfigError {
    #[error("{0} is missing")]
    Missing(&'static str),
    #[error("{0} is invalid")]
    Invalid(&'static str),
}

impl Config {
    /// Reads the configuration through `lookup`, which is `std::env` in
    /// production.
    ///
    /// # Errors
    ///
    /// Names the first variable that is missing or invalid.
    pub fn from_lookup(lookup: impl Fn(&str) -> Option<String>) -> Result<Self, ConfigError> {
        let text = |name: &'static str| lookup(name).ok_or(ConfigError::Missing(name));
        let secret =
            |name: &'static str| Secret::from_hex(&text(name)?).ok_or(ConfigError::Invalid(name));
        let list = |name: &'static str| parse_list(name, &text(name)?);
        let date = |name: &'static str| parse::<Date>(name, &text(name)?);
        let time = |name: &'static str| parse::<Time>(name, &text(name)?);
        let google_web_client_id =
            parse_client_id("GOOGLE_WEB_CLIENT_ID", &text("GOOGLE_WEB_CLIENT_ID")?)?;
        let mut google_audiences = list("GOOGLE_CLIENT_IDS")?;
        if !google_audiences.contains(&google_web_client_id) {
            google_audiences.push(google_web_client_id.clone());
        }
        let web_host = parse_client_id("PUBLIC_DOMAIN", &text("PUBLIC_DOMAIN")?)?;
        let web_origin = HeaderValue::try_from(format!("https://{web_host}"))
            .map_err(|_| ConfigError::Invalid("PUBLIC_DOMAIN"))?;

        Ok(Self {
            database_url: text("DATABASE_URL")?,
            port: lookup("PORT").map_or(Ok(DEFAULT_PORT), |value| parse("PORT", &value))?,
            backoffice_port: lookup("BACKOFFICE_PORT")
                .map_or(Ok(DEFAULT_BACKOFFICE_PORT), |value| {
                    parse("BACKOFFICE_PORT", &value)
                })?,
            public_dir: lookup("PUBLIC_DIR")
                .unwrap_or_else(|| DEFAULT_PUBLIC_DIR.to_owned())
                .into(),
            calendar: Calendar {
                first_round: date("ELECTION_FIRST_ROUND")?,
                second_round: date("ELECTION_SECOND_ROUND")?,
                hours: Hours {
                    opens: time("VOTE_OPENS_AT")?,
                    first_closes: time("FIRST_ROUND_CLOSES_AT")?,
                    second_closes: time("SECOND_ROUND_CLOSES_AT")?,
                },
            },
            voter_secret: secret("VOTER_SECRET")?,
            session_secret: secret("SESSION_SECRET")?,
            google: ProviderSettings {
                keys_url: "https://www.googleapis.com/oauth2/v3/certs".to_owned(),
                issuers: vec![
                    "https://accounts.google.com".to_owned(),
                    "accounts.google.com".to_owned(),
                ],
                audiences: google_audiences,
            },
            apple: ProviderSettings {
                keys_url: "https://appleid.apple.com/auth/keys".to_owned(),
                issuers: vec!["https://appleid.apple.com".to_owned()],
                audiences: list("APPLE_BUNDLE_IDS")?,
            },
            web_clients: WebClients {
                google: google_web_client_id,
                apple: parse_client_id("APPLE_WEB_CLIENT_ID", &text("APPLE_WEB_CLIENT_ID")?)?,
            },
            web_host,
            web_origin,
            turnstile_secret: HiddenText(text("TURNSTILE_SECRET")?),
            apple_app_id: text("APPLE_APP_ID")?,
            android_package: text("ANDROID_PACKAGE")?,
            play_service_email: text("PLAY_SERVICE_EMAIL")?,
            // An environment variable holds the PEM on a single line.
            play_service_key: HiddenText(text("PLAY_SERVICE_KEY")?.replace("\\n", "\n")),
        })
    }
}

fn parse<T: FromStr>(name: &'static str, value: &str) -> Result<T, ConfigError> {
    value.parse().map_err(|_| ConfigError::Invalid(name))
}

/// A client ID is written as is into the deletion page, so it may only hold
/// the characters that Google uses.
fn parse_client_id(name: &'static str, value: &str) -> Result<String, ConfigError> {
    let allowed = |c: char| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '_');
    if !value.is_empty() && value.chars().all(allowed) {
        Ok(value.to_owned())
    } else {
        Err(ConfigError::Invalid(name))
    }
}

fn parse_list(name: &'static str, value: &str) -> Result<Vec<String>, ConfigError> {
    let items: Vec<String> = value
        .split(',')
        .map(str::trim)
        .filter(|item| !item.is_empty())
        .map(str::to_owned)
        .collect();
    if items.is_empty() {
        Err(ConfigError::Invalid(name))
    } else {
        Ok(items)
    }
}

#[cfg(test)]
mod tests {
    use super::{Config, ConfigError};
    use jiff::civil;
    use std::{collections::HashMap, path::Path};

    const VOTER_SECRET: &str = "1111111111111111111111111111111111111111111111111111111111111111";
    const SESSION_SECRET: &str = "2222222222222222222222222222222222222222222222222222222222222222";

    fn variables() -> HashMap<&'static str, &'static str> {
        HashMap::from([
            ("DATABASE_URL", "postgres://db"),
            ("ELECTION_FIRST_ROUND", "2027-04-18"),
            ("ELECTION_SECOND_ROUND", "2027-05-02"),
            ("VOTE_OPENS_AT", "08:00"),
            ("FIRST_ROUND_CLOSES_AT", "18:00"),
            ("SECOND_ROUND_CLOSES_AT", "20:00"),
            ("VOTER_SECRET", VOTER_SECRET),
            ("SESSION_SECRET", SESSION_SECRET),
            ("GOOGLE_CLIENT_IDS", "android-client, ios-client"),
            (
                "GOOGLE_WEB_CLIENT_ID",
                "123-page.apps.googleusercontent.com",
            ),
            ("APPLE_BUNDLE_IDS", "dev.ipapps.votidien"),
            ("APPLE_WEB_CLIENT_ID", "dev.ipapps.votidien.web"),
            ("PUBLIC_DOMAIN", "votidien.example"),
            ("TURNSTILE_SECRET", "turnstile-secret"),
            ("APPLE_APP_ID", "TEAM.dev.ipapps.votidien"),
            ("ANDROID_PACKAGE", "dev.ipapps.votidien"),
            ("PLAY_SERVICE_EMAIL", "service@example.iam"),
            ("PLAY_SERVICE_KEY", "line one\\nline two"),
        ])
    }

    fn read(variables: &HashMap<&'static str, &'static str>) -> Result<Config, ConfigError> {
        Config::from_lookup(|name| variables.get(name).map(ToString::to_string))
    }

    #[test]
    fn reads_the_server_values() {
        let config = read(&variables()).unwrap();

        assert_eq!(config.database_url, "postgres://db");
        assert_eq!(config.port, 3000);
        assert_eq!(config.backoffice_port, 3001);
        assert_eq!(config.public_dir, Path::new("/srv/public"));
    }

    #[test]
    fn reads_the_calendar() {
        let calendar = read(&variables()).unwrap().calendar;

        assert_eq!(calendar.first_round, civil::date(2027, 4, 18));
        assert_eq!(calendar.second_round, civil::date(2027, 5, 2));
        assert_eq!(calendar.hours.opens, civil::time(8, 0, 0, 0));
        assert_eq!(calendar.hours.first_closes, civil::time(18, 0, 0, 0));
        assert_eq!(calendar.hours.second_closes, civil::time(20, 0, 0, 0));
    }

    #[test]
    fn reads_the_identity_providers() {
        let config = read(&variables()).unwrap();

        assert_eq!(
            config.google.keys_url,
            "https://www.googleapis.com/oauth2/v3/certs"
        );
        assert_eq!(
            config.google.issuers,
            ["https://accounts.google.com", "accounts.google.com"]
        );
        assert_eq!(
            config.google.audiences,
            [
                "android-client",
                "ios-client",
                "123-page.apps.googleusercontent.com"
            ]
        );
        assert_eq!(
            config.web_clients.google,
            "123-page.apps.googleusercontent.com"
        );
        assert_eq!(config.web_clients.apple, "dev.ipapps.votidien.web");
        assert_eq!(config.apple.keys_url, "https://appleid.apple.com/auth/keys");
        assert_eq!(config.apple.issuers, ["https://appleid.apple.com"]);
        assert_eq!(config.apple.audiences, ["dev.ipapps.votidien"]);
    }

    #[test]
    fn reads_the_secrets_and_the_device_checks() {
        let config = read(&variables()).unwrap();

        assert_eq!(config.voter_secret.as_bytes(), [0x11; 32]);
        assert_eq!(config.session_secret.as_bytes(), [0x22; 32]);
        assert_eq!(config.apple_app_id, "TEAM.dev.ipapps.votidien");
        assert_eq!(config.android_package, "dev.ipapps.votidien");
        assert_eq!(config.play_service_email, "service@example.iam");
    }

    #[test]
    fn reads_what_the_voting_page_needs() {
        let config = read(&variables()).unwrap();

        assert_eq!(config.web_host, "votidien.example");
        assert_eq!(config.web_origin, "https://votidien.example");
        assert_eq!(config.turnstile_secret.as_str(), "turnstile-secret");
    }

    #[test]
    fn the_service_key_gets_its_line_breaks_back() {
        let config = read(&variables()).unwrap();

        assert_eq!(config.play_service_key.as_str(), "line one\nline two");
    }

    #[test]
    fn debug_never_shows_the_secrets() {
        let printed = format!("{:?}", read(&variables()).unwrap());

        assert!(!printed.contains(VOTER_SECRET));
        assert!(!printed.contains("line one"));
        assert!(!printed.contains("turnstile-secret"));
        assert!(printed.contains("play_service_key: HiddenText(hidden)"));
    }

    #[test]
    fn the_port_can_be_changed() {
        let mut variables = variables();
        variables.insert("PORT", "8080");

        assert_eq!(read(&variables).unwrap().port, 8080);
    }

    #[test]
    fn the_back_office_port_and_the_public_directory_can_be_changed() {
        let mut variables = variables();
        variables.insert("BACKOFFICE_PORT", "8081");
        variables.insert("PUBLIC_DIR", "/tmp/public");

        let config = read(&variables).unwrap();

        assert_eq!(config.backoffice_port, 8081);
        assert_eq!(config.public_dir, Path::new("/tmp/public"));
    }

    #[test]
    fn names_a_missing_variable() {
        for name in variables().keys() {
            let mut incomplete = variables();
            incomplete.remove(name);

            assert_eq!(read(&incomplete), Err(ConfigError::Missing(name)), "{name}");
        }
    }

    #[test]
    fn names_an_invalid_value() {
        for name in [
            "PORT",
            "BACKOFFICE_PORT",
            "ELECTION_FIRST_ROUND",
            "ELECTION_SECOND_ROUND",
            "VOTE_OPENS_AT",
            "FIRST_ROUND_CLOSES_AT",
            "SECOND_ROUND_CLOSES_AT",
            "VOTER_SECRET",
            "SESSION_SECRET",
            "GOOGLE_WEB_CLIENT_ID",
            "APPLE_WEB_CLIENT_ID",
            "PUBLIC_DOMAIN",
        ] {
            let mut wrong = variables();
            wrong.insert(name, "not a value");

            assert_eq!(read(&wrong), Err(ConfigError::Invalid(name)), "{name}");
        }
    }

    #[test]
    fn the_web_client_is_not_listed_twice() {
        let mut variables = variables();
        variables.insert("GOOGLE_CLIENT_IDS", "123-page.apps.googleusercontent.com");

        assert_eq!(
            read(&variables).unwrap().google.audiences,
            ["123-page.apps.googleusercontent.com"]
        );
    }

    #[test]
    fn a_client_id_holds_only_the_characters_of_google() {
        for value in ["", "a\"b", "a<b", "a b"] {
            let mut wrong = variables();
            wrong.insert("GOOGLE_WEB_CLIENT_ID", value);

            assert_eq!(
                read(&wrong),
                Err(ConfigError::Invalid("GOOGLE_WEB_CLIENT_ID")),
                "{value}"
            );
        }
        let mut right = variables();
        right.insert("GOOGLE_WEB_CLIENT_ID", "A-z_0.9");

        assert_eq!(read(&right).unwrap().web_clients.google, "A-z_0.9");
    }

    #[test]
    fn an_empty_list_is_invalid() {
        for name in ["GOOGLE_CLIENT_IDS", "APPLE_BUNDLE_IDS"] {
            let mut wrong = variables();
            wrong.insert(name, " , ");

            assert_eq!(read(&wrong), Err(ConfigError::Invalid(name)), "{name}");
        }
    }
}
