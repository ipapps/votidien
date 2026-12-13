//! The HTML of the back-office, built on the server: there is no script to test.

use data::{
    candidates::{CandidateListing, CandidateRecord},
    settings::BackupRun,
    web_days::WebDay,
};
use domain::{
    calendar::{Phase, Status, paris_text},
    candidate::SEXES,
    ids::CandidateId,
    round::Round,
    tally::Duel,
};

const STYLE: &str = "
:root {
  color-scheme: light;
  --blue: #002395;
  --red: #c8102e;
  --ink: #101828;
  --muted: #475467;
  --line: #d0d5dd;
  --surface: #ffffff;
  --page: #f2f4f7;
}
* { box-sizing: border-box; }
body {
  margin: 0;
  background: var(--page);
  color: var(--ink);
  font: 16px/1.5 system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif;
}
header { background: var(--blue); color: #fff; padding: 24px 0; }
header > div, main { max-width: 680px; margin: 0 auto; padding: 0 16px; }
h1 { margin: 0; font-size: 28px; line-height: 1.2; }
header p { margin: 4px 0 0; }
main { padding-top: 16px; padding-bottom: 16px; display: grid; gap: 16px; }
section, article {
  background: var(--surface);
  border-radius: 20px;
  padding: 20px;
  display: grid;
  gap: 12px;
}
h2 { margin: 0; font-size: 20px; line-height: 1.3; }
p { margin: 0; }
form { display: grid; gap: 12px; margin: 0; }
label { display: grid; gap: 4px; font-size: 14px; color: var(--muted); }
input, select {
  font: inherit;
  color: var(--ink);
  background: var(--surface);
  border: 1px solid var(--line);
  border-radius: 12px;
  padding: 10px 12px;
  width: 100%;
}
button {
  font: inherit;
  font-weight: 600;
  color: #fff;
  background: var(--blue);
  border: 0;
  border-radius: 999px;
  padding: 10px 18px;
  cursor: pointer;
  justify-self: start;
}
button.danger { background: var(--red); }
.who { display: flex; align-items: center; gap: 12px; }
.who img, .who span.empty {
  width: 72px;
  height: 72px;
  border-radius: 50%;
  object-fit: cover;
  flex: none;
}
.who img.logo, .who span.empty.logo {
  width: 96px;
  height: 40px;
  border-radius: 6px;
  object-fit: contain;
  background: #fff;
}
.who span.empty {
  display: grid;
  place-items: center;
  background: var(--page);
  color: var(--muted);
  font-size: 12px;
  text-align: center;
}
.tag { color: var(--red); font-weight: 600; }
.note { color: var(--muted); font-size: 14px; }
table { border-collapse: collapse; font-size: 14px; font-variant-numeric: tabular-nums; }
th, td { padding: 6px 0; text-align: right; border-bottom: 1px solid var(--line); }
th:first-child, td:first-child { text-align: left; }
th { color: var(--muted); font-weight: 400; }
";

/// What the website did, and whether it may go on.
#[derive(Debug)]
pub struct Web<'a> {
    pub open: bool,
    /// The latest first.
    pub days: &'a [WebDay],
}

/// Everything the home page shows.
#[derive(Debug)]
pub struct Home<'a> {
    pub phase: &'a Phase,
    pub paused: bool,
    pub web: Web<'a>,
    pub candidates: &'a [CandidateListing],
    pub finalists: Option<&'a Duel>,
    pub published: bool,
    pub backup: Option<BackupRun>,
    /// No backup finished recently. The page says it in red.
    pub backup_is_late: bool,
}

/// Makes a text safe inside HTML, attribute values included.
fn escape(text: &str) -> String {
    text.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;")
        .replace('\'', "&#39;")
}

fn document(title: &str, subtitle: &str, content: &str) -> String {
    format!(
        "<!doctype html>
<html lang=\"fr\">
<head>
<meta charset=\"utf-8\">
<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">
<title>{title}</title>
<style>{STYLE}</style>
</head>
<body>
<header><div><h1>{title}</h1><p>{subtitle}</p></div></header>
<main>{content}</main>
</body>
</html>
"
    )
}

fn status_text(phase: &Phase) -> String {
    match (phase.status, phase.open_round) {
        (Status::Active, Some(open)) => {
            let round = match open.round {
                Round::First => "1er tour",
                Round::Second => "2e tour",
            };
            format!(
                "Actif, {round} ouvert jusqu'à {}",
                open.closes_at.strftime("%H:%M")
            )
        }
        (Status::Active, None) => "Actif, vote fermé".to_owned(),
        (Status::Silence, _) => "Silence, vote fermé".to_owned(),
        (Status::Paused, _) => "En pause, vote fermé".to_owned(),
        (Status::Finished, _) => "Terminé".to_owned(),
    }
}

fn publish_section(published: bool) -> String {
    let state = if published {
        "<p>La liste en ligne est à jour.</p>"
    } else {
        "<p class=\"tag\">Des changements ne sont pas encore en ligne.</p>"
    };
    format!(
        "<section>
<h2>Liste en ligne</h2>
{state}
<form method=\"post\" action=\"/publish\"><button>Publier la liste</button></form>
</section>"
    )
}

fn pause_section(paused: bool) -> String {
    let (state, value, class, label) = if paused {
        ("Le vote est en pause.", "false", "", "Reprendre le vote")
    } else {
        (
            "Le vote suit son calendrier.",
            "true",
            " class=\"danger\"",
            "Mettre en pause",
        )
    };
    format!(
        "<section>
<h2>Pause d'urgence</h2>
<p>{state}</p>
<form method=\"post\" action=\"/pause\">
<button name=\"paused\" value=\"{value}\"{class}>{label}</button>
</form>
</section>"
    )
}

/// Its totals name no candidate: a wave shows in how many, never in for whom.
fn web_section(web: &Web<'_>) -> String {
    let (state, value, class, label) = if web.open {
        (
            "Le vote sur le web est ouvert.",
            "false",
            " class=\"danger\"",
            "Fermer le vote sur le web",
        )
    } else {
        (
            "Le vote sur le web est fermé. Les applications votent normalement.",
            "true",
            "",
            "Ouvrir le vote sur le web",
        )
    };
    format!(
        "<section>
<h2>Vote sur le web</h2>
<p>{state}</p>
<form method=\"post\" action=\"/web\">
<button name=\"open\" value=\"{value}\"{class}>{label}</button>
</form>
{}
</section>",
        web_table(web.days)
    )
}

fn web_row(day: &WebDay) -> String {
    format!(
        "<tr><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>",
        day.day, day.sign_ins, day.first_round_votes, day.second_round_votes
    )
}

fn web_table(days: &[WebDay]) -> String {
    if days.is_empty() {
        return "<p class=\"note\">Personne n'a encore voté sur le web.</p>".to_owned();
    }
    let rows: String = days.iter().map(web_row).collect();
    format!(
        "<table><tr><th>Jour</th><th>Connexions</th><th>Votes 1er tour</th>\
         <th>Votes 2e tour</th></tr>{rows}</table>"
    )
}

fn candidate_option(candidate: &CandidateListing, chosen: Option<&CandidateId>) -> String {
    let id = &candidate.record.id;
    let selected = if chosen == Some(id) { " selected" } else { "" };
    format!(
        "<option value=\"{}\"{selected}>{}</option>",
        escape(id.as_str()),
        escape(&candidate.record.name)
    )
}

fn candidate_options(candidates: &[CandidateListing], chosen: Option<&CandidateId>) -> String {
    let running = candidates.iter().filter(|candidate| candidate.active);
    running
        .map(|candidate| candidate_option(candidate, chosen))
        .collect()
}

fn finalists_section(candidates: &[CandidateListing], finalists: Option<&Duel>) -> String {
    let first = candidate_options(candidates, finalists.map(|duel| &duel.first));
    let second = candidate_options(candidates, finalists.map(|duel| &duel.second));
    format!(
        "<section>
<h2>Vrais finalistes</h2>
<p class=\"note\">À saisir après le vrai 1er tour. Ils forment le duel de chaque jour jusqu'au vrai 2e tour.</p>
<form method=\"post\" action=\"/finalists\">
<label>Finaliste 1 <select name=\"first\" required><option value=\"\">Choisir</option>{first}</select></label>
<label>Finaliste 2 <select name=\"second\" required><option value=\"\">Choisir</option>{second}</select></label>
<button>Enregistrer les finalistes</button>
</form>
</section>"
    )
}

/// The current sex comes first, so that saving a sheet keeps it.
fn sex_options(current: Option<&str>) -> String {
    let [first, second] = SEXES;
    let (first, second) = if current == Some(second) {
        (second, first)
    } else {
        (first, second)
    };
    format!("<option>{first}</option><option>{second}</option>")
}

fn sheet_fields(sheet: Option<&CandidateRecord>) -> String {
    let name = sheet.map_or_else(String::new, |sheet| escape(&sheet.name));
    let born = sheet.map_or_else(String::new, |sheet| sheet.birth_date.to_string());
    let party = sheet.map_or_else(String::new, |sheet| escape(&sheet.party));
    let program = sheet.map_or_else(String::new, |sheet| escape(&sheet.program_url));
    let sexes = sex_options(sheet.map(|sheet| sheet.sex.as_str()));
    format!(
        "<label>Nom <input name=\"name\" value=\"{name}\" maxlength=\"120\" required></label>
<label>Sexe <select name=\"sex\">{sexes}</select></label>
<label>Date de naissance <input type=\"date\" name=\"birth_date\" value=\"{born}\" required></label>
<label>Parti <input name=\"party\" value=\"{party}\" maxlength=\"120\" required></label>
<label>Lien du programme <input type=\"url\" name=\"program_url\" value=\"{program}\" required></label>"
    )
}

fn candidate_card(candidate: &CandidateListing) -> String {
    let record = &candidate.record;
    let id = escape(record.id.as_str());
    let name = escape(&record.name);
    let portrait = if candidate.photo.is_some() {
        format!("<img src=\"/candidates/{id}/photo\" alt=\"\">")
    } else {
        "<span class=\"empty\">Sans photo</span>".to_owned()
    };
    let logo = if candidate.logo.is_some() {
        format!("<img class=\"logo\" src=\"/candidates/{id}/logo\" alt=\"\">")
    } else {
        "<span class=\"empty logo\">Sans logo</span>".to_owned()
    };
    let fields = sheet_fields(Some(record));
    let (tag, save, withdraw) = if candidate.active {
        (
            "",
            "Enregistrer",
            format!(
                "<form method=\"post\" action=\"/candidates/{id}/withdraw\">\
                 <button class=\"danger\">Retirer</button></form>"
            ),
        )
    } else {
        (
            "<p class=\"tag\">Retiré</p>",
            "Enregistrer et réintégrer",
            String::new(),
        )
    };
    format!(
        "<article>
<div class=\"who\">{portrait}<div><h2>{name}</h2><p class=\"note\">{id}</p>{tag}</div>{logo}</div>
<form method=\"post\" action=\"/candidates\">
<input type=\"hidden\" name=\"id\" value=\"{id}\">
{fields}
<button>{save}</button>
</form>
<form method=\"post\" action=\"/candidates/{id}/photo\" enctype=\"multipart/form-data\">
<label>Photo JPEG, PNG ou WebP <input type=\"file\" name=\"photo\" accept=\"image/jpeg,image/png,image/webp\" required></label>
<button>Envoyer la photo</button>
</form>
<form method=\"post\" action=\"/candidates/{id}/logo\" enctype=\"multipart/form-data\">
<label>Logo du parti JPEG, PNG ou WebP <input type=\"file\" name=\"logo\" accept=\"image/jpeg,image/png,image/webp\" required></label>
<button>Envoyer le logo</button>
</form>
{withdraw}
</article>"
    )
}

fn new_candidate_section() -> String {
    let fields = sheet_fields(None);
    format!(
        "<section>
<h2>Ajouter un candidat</h2>
<form method=\"post\" action=\"/candidates\">
<label>Identifiant, définitif <input name=\"id\" pattern=\"[a-z0-9\\-]+\" maxlength=\"64\" required></label>
{fields}
<button>Ajouter</button>
</form>
</section>"
    )
}

/// The only full page of the back-office.
#[must_use]
pub fn home(view: &Home<'_>) -> String {
    let cards: String = view.candidates.iter().map(candidate_card).collect();
    let content = [
        backup_section(view.backup.as_ref(), view.backup_is_late),
        publish_section(view.published),
        pause_section(view.paused),
        web_section(&view.web),
        finalists_section(view.candidates, view.finalists),
        cards,
        new_candidate_section(),
    ]
    .concat();
    let subtitle = format!("{}, {}", view.phase.day, status_text(view.phase));
    document("Votidien", &subtitle, &content)
}

const BYTES_PER_MB: i64 = 1_000_000;

fn backup_section(backup: Option<&BackupRun>, late: bool) -> String {
    let last = backup.map_or_else(
        || "Aucune sauvegarde pour l'instant.".to_owned(),
        |run| {
            format!(
                "Dernière sauvegarde le {}, {} Mo.",
                paris_text(run.finished_at),
                run.bytes / BYTES_PER_MB
            )
        },
    );
    let warning = if late {
        "<p class=\"tag\">Sauvegarde en retard : regarde les journaux du service backup.</p>"
    } else {
        ""
    };
    format!("<section><h2>Sauvegarde</h2><p>{last}</p>{warning}</section>")
}

/// Explains why an action was refused.
#[must_use]
pub fn problem(message: &str) -> String {
    let content = format!(
        "<section><p>{}</p><p><a href=\"/\">Revenir au back-office</a></p></section>",
        escape(message)
    );
    document("Votidien", "Action refusée", &content)
}

#[cfg(test)]
mod tests {
    use super::{Home, Web, backup_section, escape, home, problem, web_section};
    use crate::testing::{calendar, date, id, paris};
    use data::{
        candidates::{CandidateListing, CandidateRecord},
        settings::BackupRun,
        web_days::WebDay,
    };
    use domain::tally::Duel;
    use jiff::Timestamp;

    const NO_WEB: Web<'static> = Web {
        open: false,
        days: &[],
    };

    fn listing(value: &str, active: bool) -> CandidateListing {
        CandidateListing {
            record: CandidateRecord {
                id: id(value),
                name: format!("Nom {value}"),
                sex: "M".to_owned(),
                birth_date: date(1, 2),
                party: format!("Parti {value}"),
                program_url: format!("https://example.fr/{value}"),
            },
            active,
            photo: None,
            logo: None,
        }
    }

    fn page_at(now: Timestamp) -> String {
        home(&Home {
            phase: &calendar().phase_at(now, false),
            paused: false,
            web: NO_WEB,
            candidates: &[],
            finalists: None,
            published: true,
            backup: None,
            backup_is_late: false,
        })
    }

    fn page_of(candidates: &[CandidateListing], finalists: Option<&Duel>) -> String {
        home(&Home {
            phase: &calendar().phase_at(paris(1, 12, 10), false),
            paused: false,
            web: NO_WEB,
            candidates,
            finalists,
            published: true,
            backup: None,
            backup_is_late: false,
        })
    }

    #[test]
    fn every_special_character_is_escaped() {
        assert_eq!(
            escape("<a href=\"x\">'&'</a>"),
            "&lt;a href=&quot;x&quot;&gt;&#39;&amp;&#39;&lt;/a&gt;"
        );
    }

    #[test]
    fn the_header_says_where_the_vote_stands() {
        let expected = [
            (
                paris(1, 12, 10),
                "2027-01-12, Actif, 1er tour ouvert jusqu'à 18:00",
            ),
            (
                paris(1, 12, 19),
                "2027-01-12, Actif, 2e tour ouvert jusqu'à 20:00",
            ),
            (paris(1, 12, 21), "2027-01-12, Actif, vote fermé"),
            (paris(4, 16, 10), "2027-04-16, Silence, vote fermé"),
            (paris(5, 3, 10), "2027-05-03, Terminé"),
        ];

        for (now, text) in expected {
            assert!(page_at(now).contains(text), "{text}");
        }
    }

    #[test]
    fn the_header_shows_a_pause() {
        let page = home(&Home {
            phase: &calendar().phase_at(paris(1, 12, 10), true),
            paused: true,
            web: NO_WEB,
            candidates: &[],
            finalists: None,
            published: true,
            backup: None,
            backup_is_late: false,
        });

        assert!(page.contains("En pause, vote fermé"));
        assert!(page.contains("Reprendre le vote"));
        assert!(page.contains("name=\"paused\" value=\"false\""));
        assert!(!page.contains("Mettre en pause"));
    }

    #[test]
    fn a_running_vote_offers_the_pause() {
        let page = page_at(paris(1, 12, 10));

        assert!(page.contains("Mettre en pause"));
        assert!(page.contains("name=\"paused\" value=\"true\""));
        assert!(!page.contains("Reprendre le vote"));
    }

    #[test]
    fn a_closed_website_offers_to_open() {
        let section = web_section(&NO_WEB);

        assert!(section.contains("Le vote sur le web est fermé."));
        assert!(section.contains("name=\"open\" value=\"true\">Ouvrir"));
        assert!(section.contains("Personne n'a encore voté sur le web."));
        assert!(!section.contains("<table>"));
    }

    #[test]
    fn an_open_website_offers_to_close_and_shows_its_days() {
        let day = |number, sign_ins| WebDay {
            day: date(1, number),
            sign_ins,
            first_round_votes: 20,
            second_round_votes: 3,
        };

        let section = web_section(&Web {
            open: true,
            days: &[day(13, 1), day(12, 10)],
        });

        assert!(section.contains("Le vote sur le web est ouvert."));
        assert!(section.contains("name=\"open\" value=\"false\" class=\"danger\">Fermer"));
        assert!(section.contains(
            "<tr><td>2027-01-13</td><td>1</td><td>20</td><td>3</td></tr>\
             <tr><td>2027-01-12</td><td>10</td><td>20</td><td>3</td></tr>"
        ));
        assert!(!section.contains("Personne"));
    }

    #[test]
    fn the_page_says_whether_the_list_is_online() {
        let page = |published| {
            home(&Home {
                phase: &calendar().phase_at(paris(1, 12, 10), false),
                paused: false,
                web: NO_WEB,
                candidates: &[],
                finalists: None,
                published,
                backup: None,
                backup_is_late: false,
            })
        };

        assert!(page(true).contains("La liste en ligne est à jour."));
        assert!(!page(true).contains("pas encore en ligne"));
        assert!(page(false).contains("pas encore en ligne"));
        assert!(!page(false).contains("La liste en ligne est à jour."));
    }

    #[test]
    fn an_active_candidate_shows_their_sheet_and_can_withdraw() {
        let page = page_of(&[listing("a", true)], None);

        assert!(page.contains("value=\"Nom a\""));
        assert!(page.contains("value=\"2027-01-02\""));
        assert!(page.contains("value=\"Parti a\""));
        assert!(page.contains("value=\"https://example.fr/a\""));
        assert!(page.contains("action=\"/candidates/a/withdraw\""));
        assert!(page.contains("action=\"/candidates/a/photo\""));
        assert!(page.contains("action=\"/candidates/a/logo\""));
        assert!(!page.contains("réintégrer"));
    }

    #[test]
    fn a_withdrawn_candidate_can_only_come_back() {
        let page = page_of(&[listing("a", false)], None);

        assert!(page.contains("Retiré"));
        assert!(page.contains("Enregistrer et réintégrer"));
        assert!(!page.contains("/candidates/a/withdraw"));
    }

    #[test]
    fn a_sheet_keeps_its_sex() {
        let page = page_of(&[listing("a", true)], None);

        assert!(page.contains("<option>M</option><option>F</option>"));
    }

    #[test]
    fn the_last_backup_shows_its_date_and_size() {
        let run = BackupRun {
            finished_at: paris(1, 12, 21),
            bytes: 12_999_999,
        };

        let section = backup_section(Some(&run), false);

        assert!(section.contains("Dernière sauvegarde le 12/01/2027 à 21:00, 12 Mo."));
        assert!(!section.contains("en retard"));
    }

    #[test]
    fn no_backup_is_said_plainly() {
        assert!(backup_section(None, false).contains("Aucune sauvegarde pour l'instant."));
    }

    #[test]
    fn a_late_backup_is_said_in_red() {
        assert!(backup_section(None, true).contains("class=\"tag\""));
    }

    #[test]
    fn a_portrait_appears_once_there_is_a_photo() {
        let mut candidate = listing("a", true);
        assert!(page_of(std::slice::from_ref(&candidate), None).contains("Sans photo"));

        candidate.photo = Some(vec![1]);
        let page = page_of(std::slice::from_ref(&candidate), None);

        assert!(page.contains("src=\"/candidates/a/photo\""));
        assert!(!page.contains("Sans photo"));
    }

    #[test]
    fn a_logo_appears_once_there_is_one() {
        let mut candidate = listing("a", true);
        assert!(page_of(std::slice::from_ref(&candidate), None).contains("Sans logo"));

        candidate.logo = Some(vec![1]);
        let page = page_of(std::slice::from_ref(&candidate), None);

        assert!(page.contains("src=\"/candidates/a/logo\""));
        assert!(!page.contains("Sans logo"));
    }

    #[test]
    fn a_sheet_cannot_break_the_page() {
        let mut candidate = listing("a", true);
        candidate.record.name = "<script>alert(1)</script>".to_owned();
        candidate.record.party = "\"><img>".to_owned();
        candidate.record.program_url = "https://x/\"".to_owned();

        let page = page_of(&[candidate], None);

        assert!(!page.contains("<script>"));
        assert!(!page.contains("<img>"));
        assert!(!page.contains("https://x/\""));
    }

    #[test]
    fn only_running_candidates_can_be_finalists() {
        let page = page_of(&[listing("a", true), listing("b", false)], None);

        assert!(page.contains("<option value=\"a\">Nom a</option>"));
        assert!(!page.contains("<option value=\"b\""));
    }

    #[test]
    fn no_finalist_is_chosen_by_default() {
        let page = page_of(&[listing("a", true)], None);

        assert_eq!(
            page.matches("<option value=\"\">Choisir</option>").count(),
            2
        );
    }

    #[test]
    fn the_stored_finalists_are_selected() {
        let duel = Duel {
            first: id("a"),
            second: id("b"),
        };

        let page = page_of(&[listing("a", true), listing("b", true)], Some(&duel));

        assert!(page.contains("<option value=\"a\" selected>Nom a</option>"));
        assert!(page.contains("<option value=\"b\" selected>Nom b</option>"));
        assert!(page.contains("<option value=\"a\">Nom a</option>"));
        assert!(page.contains("<option value=\"b\">Nom b</option>"));
    }

    #[test]
    fn the_new_candidate_form_is_empty_and_asks_for_the_identifier() {
        let page = page_of(&[], None);

        assert!(page.contains("name=\"id\" pattern"));
        assert!(page.contains("name=\"name\" value=\"\""));
        assert!(page.contains("name=\"birth_date\" value=\"\""));
        assert!(page.contains("<option>F</option><option>M</option>"));
    }

    #[test]
    fn a_problem_is_explained_with_a_way_back() {
        let page = problem("Date <invalide>");

        assert!(page.contains("Date &lt;invalide&gt;"));
        assert!(page.contains("href=\"/\""));
    }
}
