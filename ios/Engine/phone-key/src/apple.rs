// SPDX-License-Identifier: GPL-3.0-or-later

//! Asks Apple to allow the app for seven more days, the way Xcode on a Mac does it.
//!
//! The player signs in once with the Apple ID that has signed the app. The password only proves to Apple that the
//! player knows it: it neither leaves the iPhone nor is it kept. What stays is a token that is good for such requests.
//! The rules of the talk with Apple come from the library isideload, which iloader uses too.

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Duration;

use isideload::SideloadError;
use isideload::anisette::remote_v3::{ANISETTE_STATE_KEY, RemoteV3AnisetteProvider};
use isideload::anisette::AnisetteDataGenerator;
use isideload::auth::apple_account::{AppToken, AppleAccount, TwoFactorCallbackParams, TwoFactorCallbackResponse};
use isideload::auth::grandslam::GrandSlam;
use isideload::dev::app_groups::AppGroupsApi;
use isideload::dev::app_ids::{AppId, AppIdsApi};
use isideload::dev::developer_session::DeveloperSession;
use isideload::dev::teams::{DeveloperTeam, TeamsApi};
use isideload::dev::v1::capabilities::CapabilitiesApi;
use isideload::util::storage::{InMemoryStorage, SideloadingStorage};
use rootcause::Report;
use serde::{Deserialize, Serialize};
use tokio::sync::RwLock;

use crate::Trouble;
use crate::signature::Signature;

/// Apple wants to know the computer that asks, and an iPhone cannot say that by itself. These servers of the makers of
/// iloader and SideStore make it up. They see neither the Apple ID nor the password. The next one is for when one is down.
const SERVERS: [&str; 3] = ["https://ani.iloader.app", "https://ani.sidestore.io", "https://ani.sidestore.app"];
const PATIENCE: Duration = Duration::from_secs(40);

/// What the app keeps instead of the password.
#[derive(Serialize, Deserialize)]
pub struct Account {
    pub apple_id: String,
    team: String,
    person: String,
    token: AppToken,
    /// The made up computer, so that Apple sees the same one every time.
    machine: String,
    server: String,
}

/// Apple wants a code from the player.
#[derive(Serialize)]
pub struct Question {
    /// `device`: it is on the screens of the player's devices. `sms`: it was sent to a number. `choose`: neither has worked.
    way: &'static str,
    numbers: Vec<Number>,
    /// Why Apple did not take the last answer.
    wrong: Option<String>,
}

#[derive(Serialize)]
struct Number {
    id: u32,
    text: String,
}

/// Nothing in it means that the player has given up.
#[derive(Deserialize, Default)]
pub struct Answer {
    code: Option<String>,
    sms: Option<u32>,
    #[serde(default)]
    devices: bool,
}

impl Question {
    fn new(asked: &TwoFactorCallbackParams) -> Question {
        let numbers = asked.numbers.iter().map(|number| Number { id: number.id, text: number.number_with_dial_code.clone() }).collect();
        let way = if asked.unknown { "choose" } else if asked.sms { "sms" } else { "device" };
        Question { way, numbers, wrong: asked.last_error.clone() }
    }
}

impl Answer {
    fn reply(self) -> TwoFactorCallbackResponse {
        let code: String = self.code.unwrap_or_default().chars().filter(char::is_ascii_digit).collect();
        match self.sms {
            Some(id) => TwoFactorCallbackResponse::SendSms(id),
            None if self.devices => TwoFactorCallbackResponse::SendToDevices,
            None if !code.is_empty() => TwoFactorCallbackResponse::SubmitCode(code),
            None => TwoFactorCallbackResponse::Abort,
        }
    }
}

/// `team` is the one that has signed the app: another Apple ID could not renew it.
pub async fn sign_in(
    apple_id: &str, password: &str, team: &str, ask: impl Fn(Question) -> Answer + Send + Sync,
) -> Result<Account, Trouble> {
    let mut last = Trouble::Other("no server".into());
    for server in SERVERS {
        let machine = Machine::default();
        let generator = machine.at(server)?;
        let mut account = soon(AppleAccount::new(apple_id, generator, false, None, Some(3))).await?;
        // It is made up here, before the password is used.
        let known = account.anisette_generator.get_anisette_data(account.grandslam_client.clone());
        if let Err(trouble) = soon(known).await {
            last = trouble;
            continue;
        }

        let given_up = AtomicBool::new(false);
        let asking = |asked: TwoFactorCallbackParams| {
            let reply = ask(Question::new(&asked)).reply();
            given_up.store(matches!(reply, TwoFactorCallbackResponse::Abort), Ordering::Relaxed);
            std::future::ready(Ok::<_, Report>(reply))
        };
        let end = tokio::select! {
            end = account.login(password, asking) => end,
            () = silence() => return Err(Trouble::NoAnswer("no answer to the sign-in".into())),
        };
        end.map_err(|report| if given_up.load(Ordering::Relaxed) { Trouble::Stopped } else { explain(&report) })?;

        let mut session = soon(DeveloperSession::from_account(&mut account)).await?;
        let teams = soon(session.list_teams()).await?;
        if !team.is_empty() && !teams.iter().any(|one| one.team_id == team) {
            return Err(Trouble::OtherAppleId);
        }
        return Ok(Account {
            apple_id: apple_id.into(),
            team: team.into(),
            person: session.adsid.clone(),
            token: session.token.clone(),
            machine: machine.text(),
            server: server.into(),
        });
    }
    Err(last)
}

/// A new permission in the place of the `old` one that lies in the app. `name` is what the app is called at Apple.
pub async fn new_profile(account: &Account, old: &[u8], name: &str) -> Result<Vec<u8>, Trouble> {
    let old = Signature::read(old).ok_or(Trouble::Other("the old permission cannot be read".into()))?;
    let identifier = old.app.as_deref().ok_or(Trouble::Other("the permission is for any app".into()))?;
    let mut session = account.session().await?;
    let team = DeveloperTeam { name: None, team_id: account.team.clone(), r#type: None, status: None };

    let list = soon(session.list_app_ids(&team, None)).await?.app_ids;
    let mut app = match list.into_iter().find(|one| one.identifier == identifier) {
        Some(app) => app,
        // Apple forgets the names of a free Apple ID after a week.
        None => soon(session.add_app_id(&team, name, identifier, None)).await?,
    };
    let mut new = download(&mut session, &team, &app).await?;
    if !new.1.lacks(&old).is_empty() {
        soon(session.v1_apply_capabilities_for_entitlements(&team, &app, &old.rights)).await?;
        if !old.groups().is_empty() {
            soon(app.ensure_group_feature(&mut session, &team)).await?;
        }
        for group in old.groups() {
            let group = soon(session.ensure_app_group(&team, name, &group, None)).await?;
            soon(session.assign_app_group(&team, &group, &app, None)).await?;
        }
        new = download(&mut session, &team, &app).await?;
    }
    let lacks = new.1.lacks(&old);
    if !lacks.is_empty() {
        return Err(Trouble::InstallAgain(format!("no right for {}", lacks.join(", "))));
    }
    if !new.1.knows_signer(&old) {
        return Err(Trouble::InstallAgain("signed by somebody else".into()));
    }
    Ok(new.0)
}

async fn download(session: &mut DeveloperSession, team: &DeveloperTeam, app: &AppId) -> Result<(Vec<u8>, Signature), Trouble> {
    let profile = soon(session.download_team_provisioning_profile(team, app, None)).await?;
    let bytes: Vec<u8> = profile.encoded_profile.into();
    let signature = Signature::read(&bytes).ok_or(Trouble::Other("the new permission cannot be read".into()))?;
    Ok((bytes, signature))
}

impl Account {
    async fn session(&self) -> Result<DeveloperSession, Trouble> {
        let mut last = Trouble::Other("no server".into());
        let others = SERVERS.into_iter().filter(|one| *one != self.server);
        for server in std::iter::once(self.server.as_str()).chain(others) {
            let generator = Machine::from(&self.machine).at(server)?;
            let info = soon(generator.get_client_info()).await?;
            let client = Arc::new(soon(GrandSlam::new(info, false, None)).await?);
            let mut session = DeveloperSession::new(self.token.clone(), self.person.clone(), client, generator);
            match soon(session.get_headers()).await {
                Ok(_) => return Ok(session),
                Err(trouble) => last = trouble,
            }
        }
        Err(last)
    }
}

/// Holds the made up computer, which the library would like to keep by itself.
#[derive(Clone, Default)]
struct Machine(Arc<InMemoryStorage>);

impl Machine {
    fn from(text: &str) -> Machine {
        let machine = Machine::default();
        let _ = machine.store(ANISETTE_STATE_KEY, text);
        machine
    }

    fn text(&self) -> String {
        self.retrieve(ANISETTE_STATE_KEY).ok().flatten().unwrap_or_default()
    }

    fn at(&self, server: &str) -> Result<AnisetteDataGenerator, Trouble> {
        // The second time it is refused, which is fine.
        let _ = rustls::crypto::ring::default_provider().install_default();
        let provider = RemoteV3AnisetteProvider::new(server, Box::new(self.clone()), "0".into()).map_err(|report| explain(&report))?;
        Ok(AnisetteDataGenerator::new(Arc::new(RwLock::new(provider))))
    }
}

impl SideloadingStorage for Machine {
    fn store(&self, key: &str, value: &str) -> Result<(), Report> {
        self.0.store(key, value)
    }
    fn retrieve(&self, key: &str) -> Result<Option<String>, Report> {
        self.0.retrieve(key)
    }
    fn delete(&self, key: &str) -> Result<bool, Report> {
        self.0.delete(key)
    }
}

/// Nothing here may take longer than a player is ready to wait.
async fn soon<T>(work: impl Future<Output = Result<T, Report>>) -> Result<T, Trouble> {
    match tokio::time::timeout(PATIENCE, work).await {
        Ok(end) => end.map_err(|report| explain(&report)),
        Err(_) => Err(Trouble::NoAnswer("no answer in time".into())),
    }
}

/// Ends when nothing has happened for long. While the player types the code this thread stands still, and so does the count.
async fn silence() {
    for _ in 0..PATIENCE.as_secs() {
        tokio::time::sleep(Duration::from_secs(1)).await;
    }
}

fn explain(report: &Report) -> Trouble {
    let apple = report.iter_reports().find_map(|one| match one.downcast_current_context::<SideloadError>()? {
        // "Your session has expired. Please log in."
        SideloadError::DeveloperError(1100, _) => Some(Trouble::SignInAgain),
        SideloadError::AuthWithMessage(code, words) | SideloadError::DeveloperError(code, words) => Some(Trouble::Refused(*code, words.clone())),
        _ => None,
    });
    if let Some(trouble) = apple {
        return trouble;
    }
    let mut parts: Vec<String> = vec![];
    for one in report.iter_reports() {
        parts.push(one.format_current_context().to_string().trim().to_string());
        let mut source = one.current_context_error_source();
        while let Some(error) = source {
            parts.push(error.to_string());
            source = error.source();
        }
    }
    parts.dedup();
    let words = parts.join(": ");
    if words.contains("401 Unauthorized") {
        Trouble::SignInAgain
    } else if ["error sending request", "dns error", "connect"].iter().any(|sign| words.contains(sign)) {
        Trouble::NoAnswer(words)
    } else {
        Trouble::Other(words)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use isideload::auth::apple_account::TrustedNumber;

    fn asked(unknown: bool, sms: bool) -> TwoFactorCallbackParams {
        let number = TrustedNumber { number_with_dial_code: "+996 ••• ••• •12".into(), last_two_digits: "12".into(), push_mode: "sms".into(), id: 3 };
        TwoFactorCallbackParams { last_error: Some("Wrong code".into()), unknown, sms, numbers: vec![number], selected_number_id: None }
    }

    #[test]
    fn a_question_says_where_the_code_is() {
        let text = serde_json::to_string(&Question::new(&asked(false, false))).unwrap();
        assert_eq!(text, r#"{"way":"device","numbers":[{"id":3,"text":"+996 ••• ••• •12"}],"wrong":"Wrong code"}"#);
        assert_eq!(Question::new(&asked(false, true)).way, "sms");
        assert_eq!(Question::new(&asked(true, false)).way, "choose");
    }

    #[test]
    fn an_answer_is_a_code_or_another_way() {
        let reply = |text: &str| format!("{:?}", serde_json::from_str::<Answer>(text).unwrap_or_default().reply());
        assert_eq!(reply(r#"{"code":"123 456"}"#), r#"SubmitCode("123456")"#);
        assert_eq!(reply(r#"{"sms":3}"#), "SendSms(3)");
        assert_eq!(reply(r#"{"devices":true}"#), "SendToDevices");
        for nothing in ["{}", r#"{"code":""}"#, "broken"] {
            assert_eq!(reply(nothing), "Abort");
        }
    }

    #[test]
    fn refusals_of_apple_are_told_apart() {
        let auth = rootcause::report!(SideloadError::AuthWithMessage(-20101, "Wrong".into())).context("sign in");
        assert!(matches!(explain(&auth.into()), Trouble::Refused(-20101, words) if words == "Wrong"));
        let old = rootcause::report!(SideloadError::DeveloperError(1100, "Your session has expired".into())).context("list");
        assert!(matches!(explain(&old.into()), Trouble::SignInAgain));
        let other = rootcause::report!(std::io::Error::other("strange")).context("something");
        assert!(matches!(explain(&other.into()), Trouble::Other(words) if words.contains("strange")));
    }

    /// Made by Installer/containizer.py, see Tests/installer/check.py.
    #[test]
    fn the_sign_in_of_the_installer_is_understood() {
        let account: Account = serde_json::from_str(include_str!("../../../Tests/installer/sign-in.json")).unwrap();
        assert_eq!((account.team.as_str(), account.token.expiry), ("TEAM123456", 1_800_000_000_000));
        let computer = Machine::from(&account.machine).retrieve_data(ANISETTE_STATE_KEY).unwrap().unwrap();
        // The names in the library's AnisetteState, which nobody else may see.
        let computer: plist::Dictionary = plist::from_bytes(&computer).unwrap();
        let data = |name: &str| computer.get(name).and_then(plist::Value::as_data).unwrap();
        assert_eq!(data("keychain_identifier"), (0..16).collect::<Vec<u8>>());
        assert_eq!(data("adi_pb"), b"made up");
    }

    #[test]
    fn the_same_computer_comes_back() {
        assert_eq!(Machine::from("made up").text(), "made up");
        assert_eq!(Machine::default().text(), "");
    }

    /// Talks to the real servers, with an Apple ID that does not exist. Only by hand: cargo test -- --ignored
    #[tokio::test]
    #[ignore]
    async fn apple_answers() {
        let nobody = sign_in("nobody@containizer.invalid", "not a password", "", |_| Answer::default()).await;
        let trouble = nobody.err().expect("nobody can sign in");
        println!("{trouble:?}");
        assert!(matches!(trouble, Trouble::Refused(..)));
    }
}
