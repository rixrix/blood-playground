---
afx: true
type: SPRINT
status: Draft
owner: "@richard-sentino"
version: "1.0"
created_at: "2026-12-27T12:47:34.000Z"
updated_at: "2026-12-27T13:05:36.000Z"
tags: ["kdbx-reader", "sprint"]
approval:
  spec: Draft
  design: Draft # gated on spec: Approved
  tasks: Draft # gated on design: Approved
---

# KDBX Reader — Sprint Brief

> **Written after the code.** The reader started as a quick experiment. This brief records what was built, why, and what is still open, so the next change starts from a spec.
>
> A ticked box means the coding agent checked it. Maintainer sign-off is the Human column in [Work Sessions](#4-work-sessions).

---

<!-- SPRINT-SECTION-START: SPEC -->

## References

- **Sample**: [README](../../../security/kdbx-reader/README.md), with real input and output
- **Blood**: [AES block request #5126](https://github.com/anomalyco/blood/issues/5126), [draft PR #1271](https://github.com/anomalyco/blood/pull/1271)
- **Format**: [KDBX 4 notes from KeePass](https://keepass.info/help/kb/kdbx.html)
- **Format used here**: [AgenticFlowX](https://agenticflowx.github.io/) sprint, one file for spec, design and tasks

---

## 1. Spec

### Problem Statement

Is Blood's standard library ready for a real security format? Reading a KDBX password vault answers that quickly. One small file needs key derivation, HMAC, a cipher, compression, binary parsing and XML, and it only opens if all of them are right.

### User Stories

**As a** developer trying Blood
**I want** a complete, readable example that opens a real encrypted file
**So that** I can judge the language on more than a hello world

**As a** Blood maintainer
**I want** to see exactly which missing piece stops a real program
**So that** I can decide whether it belongs in the standard library

### Requirements

#### Functional Requirements

| ID | Requirement | Priority |
| --- | --- | --- |
| [FR-1] | Open a KDBX 4 vault from its bytes and a password. Return each entry's group, fields, protected flags and number of older versions | Must Have |
| [FR-2] | Support ChaCha20 vaults with Argon2id or Argon2d | Must Have |
| [FR-3] | Support AES-256 vaults with Argon2 or AES-KDF | Should Have |
| [FR-4] | Refuse a wrong password, a changed or cut-off file, or an unsupported format, each with a named error | Must Have |
| [FR-5] | List a vault from the command line without showing protected values | Must Have |

#### Non-Functional Requirements

| ID | Requirement | Target |
| --- | --- | --- |
| [NFR-1] | Correctness | Every field matches KeePassXC's own export |
| [NFR-2] | Untrusted input | Check integrity before decrypting. Cap key-derivation work and unpacked size |
| [NFR-3] | Portability | Blood only, no FFI. Runs on a released Blood once it has AES block decryption |
| [NFR-4] | Test data | Synthetic vaults with public passwords only |

### Acceptance Criteria

| Done | Criterion | For | Evidence |
| --- | --- | --- | --- |
| [x] | A ChaCha20 vault with Argon2id opens, and all four entries are right | [FR-1] [FR-2] | Test `matches the KeePassXC export` |
| [x] | A ChaCha20 vault with Argon2d, written by the original KeePass, opens | [FR-2] | Run by hand. The steps are in the README |
| [x] | A wrong password gives `WrongKey` | [FR-4] | Test `refuses a wrong password` |
| [x] | Changed or cut-off files are refused | [FR-4] | Tests `refuses changed bytes`, `refuses every truncated header`, `refuses a truncated body` |
| [x] | Unsupported ciphers and versions are named | [FR-4] | Test `names what it cannot read` |
| [x] | Excessive key-derivation work or unpacked size is refused | [NFR-2] | Tests `caps KDF work before doing it`, `caps the unpacked size` |
| [x] | The command line hides protected values | [FR-5] | Output in the README |
| [x] | AES vaults open with Argon2id and with AES-KDF | [FR-3] | Tests `opens an AES vault with Argon2id`, `opens an AES vault with AES-KDF`, `opens a vault made with KeePassXC` |
| [x] | Changed AES vaults and excessive AES-KDF rounds are refused | [FR-3] [NFR-2] | Tests `refuses a changed AES vault`, `caps AES-KDF rounds before doing them` |
| [x] | 12 vaults, 50 entries and 292 fields match KeePassXC's export | [NFR-1] | Compared with KeePassXC 2.8.0 |
| [ ] | AES vaults open on a released Blood | [FR-3] [NFR-3] | Waiting for [Blood #8926](https://github.com/anomalyco/blood/issues/8926) |

### Non-Goals (Out of Scope)

- Real vaults. Blood's cryptography is unaudited, and so is this reader.
- Writing or editing vaults.
- Key files, attachments, Twofish and KDBX 3.

### Open Questions

| # | Question | Status | Blocking | Resolution |
| --- | --- | --- | --- | --- |
| 1 | Will Blood add AES block decryption? | Open | [NFR-3] | Asked in [#8926](https://github.com/anomalyco/blood/issues/8926) |
| 2 | Does the AES addition run in constant time? | Open | No | It uses no lookup tables, but Blood's timing tools haven't been run on it |
| 3 | Should decrypted entries be wiped from memory? | Open | No | Needed before anyone could consider real use |

### Dependencies

- Blood 0.0.25 and its `xml` package.
- For AES: `std.crypto.AesKey`, tracked in [a draft PR on our Blood fork](https://github.com/rixrix/blood/pull/1). See [DES-BLOOD](#des-blood-what-blood-needs-for-aes).

<!-- SPRINT-SECTION-END: SPEC -->

---

<!-- SPRINT-SECTION-START: DESIGN -->

## 2. Design

### [DES-OVR] Overview

A library that turns bytes and a password into a `Vault`, and a small program that prints it. The library reads no files and prints nothing, so tests can pass it damaged vaults directly.

### [DES-ARCH] Architecture

```text
file bytes + password
  │
  ├─ read_header       version, cipher, key-derivation settings; applies the limits
  ├─ Argon2 / AES-KDF  password → key
  ├─ header HMAC       wrong password stops here
  ├─ read_blocks       checks every block's HMAC
  ├─ decrypt, gunzip   ChaCha20 or AES-256-CBC
  ├─ read_inner        sets up the stream for protected values
  └─ read_xml          entries, with protected values decrypted in order
  │
  ▼
Vault
```

The [README](../../../security/kdbx-reader/README.md#what-happens-in-between) lists the Blood API behind each step.

### [DES-DEC] Key Decisions

| Decision | Options considered | Choice | Why |
| --- | --- | --- | --- |
| Language boundary | Bind a C library, or write it in Blood | Blood only | The point is to test Blood, and a binding would hide the gaps |
| Order of checks | Decrypt then check, or check then decrypt | Check every HMAC first | Nothing unauthenticated reaches the cipher, gzip or XML code |
| Protected values | Decrypt only what's shown, or all of them | All, in document order | They share one keystream, so skipping one breaks every later one |
| AES support | Wait, or change Blood | Change Blood in a fork, and keep the reader on `main` | One branch to read and link to. [The ChaCha20-only version](https://github.com/rixrix/blood-playground/tree/8e87cf6145c3b11174700608a796d16d748db6b5/security/kdbx-reader) still runs on a released Blood |
| CBC code | In the reader, or next to `AesKey` | Next to `AesKey` | It can decrypt 16 blocks at a time. Blood may prefer it elsewhere |

### [DES-BLOOD] What Blood needs for AES

#### The gap

AES in CBC mode encrypts with the cipher and decrypts with its inverse. Blood's `std.crypto` has only the forward cipher, private to AES-GCM, which never needs the inverse. A program can't add it without writing AES again.

| Need | Used for | In Blood |
| --- | --- | --- |
| Decrypt AES blocks | The contents of every AES vault | Missing |
| Encrypt single AES blocks | AES-KDF, the older key derivation: 1,000,000 rounds in `keepassxc-sample.kdbx` | Requested in [#5126](https://github.com/anomalyco/blood/issues/5126), drafted in [#1271](https://github.com/anomalyco/blood/pull/1271) |

This isn't only about KDBX. Encrypted PDFs need AES-CBC decryption too ([#3871](https://github.com/anomalyco/blood/issues/3871)).

#### Smallest useful API

```blood
let k = std.crypto.AesKey.new(key)?   // 16 or 32 bytes
k.encrypt_block(mut block)            // 16 bytes, in place
k.decrypt_block(mut block)            // 16 bytes, in place
k.wipe()
```

A form that takes many blocks would be faster, because the bit-sliced core works on 16 at a time. CBC can stay outside `std`: after decryption it is one XOR per block. Our version includes `cbc_decrypt_into` so the reader can decrypt in batches.

#### How our version works

- Two new files and no compiler change: `std/crypto/aes_key.blood` and its tests.
- The inverse S-box is the existing forward circuit, `aes_sub_core`, with a linear step before and after it. There are no lookup tables and no branches on secret data.
- Encryption uses AES instructions when the machine has them. Decryption is always bit-sliced.
- Round keys and scratch buffers are cleared after use.

#### How it was checked

| Check | Result |
| --- | --- |
| FIPS 197 appendix C, AES-128 and AES-256, both directions | Match |
| NIST SP 800-38A F.2, CBC decryption, AES-128 and AES-256 | Match |
| `openssl enc` (LibreSSL 3.3.6), 528 bytes, plus every length from 0 to 33 blocks | Match |
| Hardware against bit-sliced encryption, random keys and blocks | Agree |
| Dev build, release build and the VM | 6 of 6 tests pass in each |
| Blood's existing AES-GCM tests | 27 of 27 still pass |
| Ten AES vaults against KeePassXC's export | Every field matches |

Checked on Blood 0.0.25, macOS 26.6.1 arm64. Not checked: constant-time behaviour with BINSEC or `ctgrind`, other platforms, and independent cryptography review.

#### Alternatives

- **Bind a C library:** works today, but the package is no longer pure Blood.
- **Write AES in each package:** easy to get wrong, and simple versions use lookup tables that can leak the key through timing.

### [DES-API] API

```blood
pub fn open(file: [u8], password: [u8]) -> Vault fails { Error }
pub fn open_with(file: [u8], password: [u8], limits: Limits) -> Vault fails { Error }
pub fn Entry.value(e: Entry, key: str) -> str
```

### [DES-FILES] Files

| File in `security/kdbx-reader/` | Purpose |
| --- | --- |
| `kdbx.blood` | The reader |
| `main.blood` | The command-line program |
| `kdbx_tests.blood` | Tests |
| `fixtures/` | Synthetic vaults |

### [DES-SEC] Security

- The header is untrusted until its HMAC passes, so the limits on memory, iterations and AES rounds apply before any key derivation.
- Hashes and HMACs are compared in constant time with `std.crypto.ct_eq` and `hmac_sha256_verify`.
- AES padding is checked only after the HMACs pass, so a padding error reveals nothing useful.
- Keys are wiped after use. Decrypted entries aren't, which is one reason this is for test vaults only.

### [DES-ERR] Errors

| Situation | Error |
| --- | --- |
| Not a KDBX file, or an unsupported version, cipher or key derivation | `NotKdbx`, `UnsupportedVersion`, `UnsupportedCipher`, `UnsupportedKdf` |
| The file asks for too much work | `KdfTooCostly` |
| Wrong password | `WrongKey` |
| Damaged header or data | `HeaderHashMismatch`, `BadHeader`, `Truncated`, `BlockHmacMismatch` |
| Bad contents after decryption | `Decompress`, `BadInnerHeader`, `BadXml`, `UnsupportedStream` |

### [DES-TEST] Testing

- Expected values come from KeePassXC, never from this reader.
- Damage tests change or cut real vaults and expect a specific error.
- Six deliberate breaks, such as skipping an integrity check, were each caught by the tests on the ChaCha20 version.

<!-- SPRINT-SECTION-END: DESIGN -->

---

<!-- SPRINT-SECTION-START: TASKS -->

## 3. Tasks

### Phase 1: ChaCha20 reader on released Blood

#### 1.1 Reader

<!-- files: security/kdbx-reader/kdbx.blood -->
<!-- @see docs/specs/kdbx-reader/kdbx-reader.md [FR-1] [FR-2] [FR-4] [DES-ARCH] [DES-SEC] -->

- [x] Read the header, check it and derive the key
- [x] Check, decrypt and unpack the contents
- [x] Read entries and protected values

#### 1.2 Command line and tests

<!-- files: security/kdbx-reader/main.blood, security/kdbx-reader/kdbx_tests.blood -->
<!-- @see docs/specs/kdbx-reader/kdbx-reader.md [FR-5] [NFR-1] [DES-TEST] -->

- [x] List entries and hide protected values
- [x] Test against KeePassXC's export and damaged files

### Phase 2: AES vaults, using our Blood fork

#### 2.1 AES support

<!-- files: security/kdbx-reader/kdbx.blood, security/kdbx-reader/kdbx_tests.blood -->
<!-- @see docs/specs/kdbx-reader/kdbx-reader.md [FR-3] [NFR-2] [DES-DEC] -->

- [x] Add `AesKey` to a fork of Blood
- [x] Open AES vaults with Argon2 and AES-KDF
- [x] Convert Windows line endings as the XML standard requires

### Phase 3: Back to a released Blood

#### 3.1 AES on released Blood

<!-- @see docs/specs/kdbx-reader/kdbx-reader.md [FR-3] [NFR-3] [DES-BLOOD] -->

- [x] Track the change in [a draft PR on our fork](https://github.com/rixrix/blood/pull/1)
- [x] Ask Blood for AES block decryption: [#8926](https://github.com/anomalyco/blood/issues/8926)
- [ ] Switch to Blood's version when it ships, and drop the fork setup

### Cross-Reference Index

| Task | Spec requirement | Design section |
| --- | --- | --- |
| 1.1 | [FR-1] [FR-2] [FR-4] [NFR-2] | [DES-ARCH] [DES-SEC] [DES-ERR] |
| 1.2 | [FR-5] [NFR-1] [NFR-4] | [DES-API] [DES-TEST] |
| 2.1 | [FR-3] [NFR-2] | [DES-DEC] [DES-SEC] |
| 3.1 | [FR-3] [NFR-3] | [DES-BLOOD] [DES-DEC] |

<!-- SPRINT-SECTION-END: TASKS -->

---

<!-- SPRINT-SECTION-START: SESSIONS -->

## 4. Work Sessions

<!-- IMPORTANT: This section MUST remain the LAST section in kdbx-reader.md. Do not add content below it. -->

| Date | Task | Action | Files Modified | Agent | Human |
| --- | --- | --- | --- | --- | --- |
| 2026-12-28 | 1.1, 1.2 | Built and tested the ChaCha20 reader | Reader, command line, tests | [x] | [ ] |
| 2026-12-28 | 2.1 | Added AES on a branch and compared 12 vaults with KeePassXC | Reader, tests | [x] | [ ] |
| 2026-12-28 | Spec | Wrote this brief from the finished code and linked the two | Sprint brief, journal | [x] | [ ] |
| 2026-12-28 | 3.1 | Filed the Blood request and moved AES support to `main` | READMEs, sprint brief, journal | [x] | [ ] |

<!-- SPRINT-SECTION-END: SESSIONS -->
