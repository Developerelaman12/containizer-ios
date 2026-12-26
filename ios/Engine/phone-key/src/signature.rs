// SPDX-License-Identifier: GPL-3.0-or-later

//! What Apple has allowed an app: a list of rights inside a signed envelope.

use plist::{Dictionary, Value};

const GROUPS: &str = "com.apple.security.application-groups";

pub struct Signature {
    pub rights: Dictionary,
    /// The name of the app at Apple. None if it is for any app.
    pub app: Option<String>,
    certificates: Vec<Vec<u8>>,
}

impl Signature {
    pub fn read(envelope: &[u8]) -> Option<Signature> {
        let start = find(envelope, b"<?xml")?;
        let end = start + find(&envelope[start..], b"</plist>")? + b"</plist>".len();
        let list: Dictionary = plist::from_bytes(&envelope[start..end]).ok()?;
        let rights = list.get("Entitlements")?.as_dictionary()?.clone();
        // The first part of the name is the team.
        let name = rights.get("application-identifier")?.as_string()?.split_once('.')?.1;
        let app = (!name.contains('*')).then(|| name.to_string());
        let certificates = list.get("DeveloperCertificates")?.as_array()?.iter().filter_map(|one| Some(one.as_data()?.to_vec())).collect();
        Some(Signature { rights, app, certificates })
    }

    pub fn groups(&self) -> Vec<String> {
        let list = self.rights.get(GROUPS).and_then(Value::as_array);
        list.into_iter().flatten().filter_map(|one| Some(one.as_string()?.to_string())).collect()
    }

    /// The rights of the `old` one that this one does not give. An app would not open with it.
    pub fn lacks(&self, old: &Signature) -> Vec<String> {
        let mut missing: Vec<String> = old.rights.keys().filter(|right| !self.rights.contains_key(right)).cloned().collect();
        let groups = self.groups();
        if old.groups().iter().any(|group| !groups.contains(group)) && !missing.iter().any(|right| right == GROUPS) {
            missing.push(GROUPS.into());
        }
        missing
    }

    /// Whether whoever has signed the app with the `old` one is still known.
    pub fn knows_signer(&self, old: &Signature) -> bool {
        old.certificates.iter().any(|one| self.certificates.contains(one))
    }
}

fn find(all: &[u8], part: &[u8]) -> Option<usize> {
    all.windows(part.len()).position(|here| here == part)
}

#[cfg(test)]
pub mod tests {
    use super::*;

    pub fn envelope(rights: &str, certificate: &str) -> Vec<u8> {
        let list = format!(
            r#"<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>
            <key>DeveloperCertificates</key><array><data>{certificate}</data></array>
            <key>Entitlements</key><dict><key>application-identifier</key><string>TEAM123456.app.containizer.TEAM123456</string>{rights}</dict>
            </dict></plist>"#
        );
        [b"\x30\x82 something signed ".as_slice(), list.as_bytes(), b"\x00\x01 more of it </plist>"].concat()
    }

    #[test]
    fn reads_what_is_in_the_envelope() {
        let signature = Signature::read(&envelope("<key>get-task-allow</key><true/>", "AAEC")).unwrap();
        assert_eq!(signature.app.as_deref(), Some("app.containizer.TEAM123456"));
        assert!(signature.rights.contains_key("get-task-allow") && signature.groups().is_empty());
        assert!(Signature::read(b"not an envelope").is_none());
        assert!(Signature::read(b"<?xml broken </plist>").is_none());
    }

    #[test]
    fn sees_what_a_new_one_lacks() {
        let read = |rights: &str, certificate: &str| Signature::read(&envelope(rights, certificate)).unwrap();
        let group = |name: &str| format!("<key>{GROUPS}</key><array><string>{name}</string></array>");
        let old = read(&format!("<key>get-task-allow</key><true/><key>memory</key><true/>{}", group("a")), "AAEC");
        assert_eq!(read("<key>get-task-allow</key><true/>", "AAEC").lacks(&old), ["memory", GROUPS]);
        assert_eq!(read(&format!("<key>get-task-allow</key><true/><key>memory</key><true/>{}", group("b")), "AAEC").lacks(&old), [GROUPS]);
        assert!(old.lacks(&old).is_empty());
        assert!(read("", "AAEC").knows_signer(&old) && !read("", "AwQF").knows_signer(&old));
    }
}
