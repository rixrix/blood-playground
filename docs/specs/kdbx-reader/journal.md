---
afx: true
type: JOURNAL
owner: "@richard-sentino"
created_at: "2026-12-27T12:47:34.000Z"
updated_at: "2026-12-27T13:05:36.000Z"
tags: ["kdbx-reader", "journal"]
---

# Journal - KDBX Reader

<!-- prefix: KR -->

## Captures

---

## Discussions

### KR-D001 - What building it taught us

`status:active` `2026-12-27T12:47:34.000Z` `[blood, aes, xml]`

**Context**: The [sprint brief](kdbx-reader.md) was written after the reader worked. These are the points worth keeping from the build.

**Summary**: Blood's standard library covered everything a ChaCha20 vault needs. AES vaults needed block decryption, which it doesn't have. Comparing with KeePassXC found a bug the reader's own tests had missed.

**Decisions**:

- Keep AES on a branch until Blood can do it, so `main` always runs on a release.
- Take expected values from KeePassXC, not from this reader.
- Download the vault written by KeePass instead of copying it, because its project uses a different license.

**Notes**:

- **[KR-D001.N1]** **[2026-12-27T12:47:34.000Z]** The reader kept Windows line endings that the XML standard says to convert. `xml.Scanner` leaves this to its caller. Fixed on `feat/aes-vaults` and still open on `main`. `[xml]`
- **[KR-D001.N2]** **[2026-12-27T12:47:34.000Z]** `keepassxc-cli` picks the oldest format that fits a vault's contents, so the sample vault needed a group tag to be saved as KDBX 4.1. `[fixtures]`
- **[KR-D001.N3]** **[2026-12-27T13:05:36.000Z]** Changed the first decision: AES support moves to `main`, so there is one branch to read and link to. Until Blood has AES block decryption, `main` needs our fork. This also brings the line-ending fix from N1 to `main`. `[aes, main]`

**Related Files**: security/kdbx-reader/kdbx.blood, security/kdbx-reader/kdbx_tests.blood
**Participants**: @richard-sentino
