const MAX_ID_LENGTH: usize = 64;
const MAX_TEXT_LENGTH: usize = 120;
const SECURE_LINK: &str = "https://";
/// The sexes of a sheet. The app deduces « Président » or « Présidente » from them.
pub const SEXES: [&str; 2] = ["F", "M"];

/// What a candidate sheet can get wrong.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Mistake {
    Id,
    Name,
    Party,
    ProgramUrl,
    Sex,
}

/// Checks a sheet typed in the back-office. The identifier is final, so it
/// stays plain: lowercase letters, digits and dashes.
///
/// # Errors
///
/// Names the first field that cannot be published.
pub fn check_sheet(id: &str, name: &str, party: &str, program_url: &str) -> Result<(), Mistake> {
    if !is_plain_id(id) {
        Err(Mistake::Id)
    } else if !is_short_text(name) {
        Err(Mistake::Name)
    } else if !is_short_text(party) {
        Err(Mistake::Party)
    } else if !is_secure_link(program_url) {
        Err(Mistake::ProgramUrl)
    } else {
        Ok(())
    }
}

/// Checks the sex chosen in the back-office.
///
/// # Errors
///
/// Refuses anything but the two known values.
pub fn check_sex(sex: &str) -> Result<(), Mistake> {
    if SEXES.contains(&sex) {
        Ok(())
    } else {
        Err(Mistake::Sex)
    }
}

fn is_plain_id(id: &str) -> bool {
    let is_plain = |c: char| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-';
    !id.is_empty() && id.len() <= MAX_ID_LENGTH && id.chars().all(is_plain)
}

fn is_short_text(text: &str) -> bool {
    !text.trim().is_empty() && text.chars().count() <= MAX_TEXT_LENGTH
}

/// Only an `https` link can reach the app, which rules out `javascript:` and
/// the like.
fn is_secure_link(link: &str) -> bool {
    link.len() > SECURE_LINK.len()
        && link.starts_with(SECURE_LINK)
        && !link.chars().any(char::is_whitespace)
}

#[cfg(test)]
mod tests {
    use super::{MAX_ID_LENGTH, MAX_TEXT_LENGTH, Mistake, SEXES, check_sex, check_sheet};

    const LINK: &str = "https://example.fr/programme";

    #[test]
    fn only_the_two_sexes_are_accepted() {
        for sex in SEXES {
            assert_eq!(check_sex(sex), Ok(()));
        }
        for sex in ["", "f", "X"] {
            assert_eq!(check_sex(sex), Err(Mistake::Sex));
        }
    }

    #[test]
    fn a_complete_sheet_is_accepted() {
        assert_eq!(
            check_sheet("jeanne-ferrand-2", "Jeanne", "Parti", LINK),
            Ok(())
        );
    }

    #[test]
    fn an_identifier_stays_plain() {
        for id in ["", "Jeanne", "jean ne", "jeanne/../x", "jéanne", "a_b"] {
            assert_eq!(check_sheet(id, "Jeanne", "Parti", LINK), Err(Mistake::Id));
        }
    }

    #[test]
    fn an_identifier_has_a_maximum_length() {
        let longest = "a".repeat(MAX_ID_LENGTH);
        let too_long = "a".repeat(MAX_ID_LENGTH + 1);

        assert_eq!(check_sheet(&longest, "Jeanne", "Parti", LINK), Ok(()));
        assert_eq!(
            check_sheet(&too_long, "Jeanne", "Parti", LINK),
            Err(Mistake::Id)
        );
    }

    #[test]
    fn a_name_and_a_party_cannot_be_blank() {
        assert_eq!(check_sheet("a", "  ", "Parti", LINK), Err(Mistake::Name));
        assert_eq!(check_sheet("a", "Jeanne", "  ", LINK), Err(Mistake::Party));
    }

    #[test]
    fn a_text_has_a_maximum_length_in_characters() {
        let longest = "é".repeat(MAX_TEXT_LENGTH);
        let too_long = "é".repeat(MAX_TEXT_LENGTH + 1);

        assert_eq!(check_sheet("a", &longest, &longest, LINK), Ok(()));
        assert_eq!(
            check_sheet("a", &too_long, "Parti", LINK),
            Err(Mistake::Name)
        );
        assert_eq!(
            check_sheet("a", "Jeanne", &too_long, LINK),
            Err(Mistake::Party)
        );
    }

    #[test]
    fn a_program_link_must_be_a_secure_link() {
        for link in [
            "",
            "https://",
            "http://example.fr",
            "javascript:alert(1)",
            "https://example.fr/un programme",
        ] {
            assert_eq!(
                check_sheet("a", "Jeanne", "Parti", link),
                Err(Mistake::ProgramUrl),
                "{link}"
            );
        }
    }

    #[test]
    fn the_shortest_link_is_accepted() {
        assert_eq!(check_sheet("a", "Jeanne", "Parti", "https://a"), Ok(()));
    }
}
