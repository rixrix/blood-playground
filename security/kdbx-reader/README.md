# KDBX reader

Opens an encrypted password vault and lists what's inside, in about 500 lines of Blood with no FFI.

KDBX is the file format used by KeePass and compatible password managers. It makes a good test for a young language: one small file needs key derivation, HMAC, a cipher, gzip, binary parsing and XML, and a single wrong byte anywhere means nothing opens.

The [sprint spec](../../docs/specs/kdbx-reader/kdbx-reader.md) has the requirements, design decisions and open questions.

Written for Blood 0.0.25. **Test vaults only:** Blood is pre-alpha, its cryptography is unaudited, and this reader doesn't wipe decrypted entries from memory.

> **It needs a small change to Blood.** AES vaults use `AesKey`, which isn't in any Blood release yet ([requested here](https://github.com/anomalyco/blood/issues/8926)). [Run it](#run-it) has the setup. To try a released Blood instead, use [the ChaCha20-only version](https://github.com/rixrix/blood-playground/tree/8e87cf6145c3b11174700608a796d16d748db6b5/security/kdbx-reader).

## What goes in

`fixtures/kdbx4-keepassxc-chacha20.kdbx` is a 2,550-byte vault holding made-up logins. From outside, only the header is readable:

```text
$ xxd fixtures/kdbx4-keepassxc-chacha20.kdbx | head -3
00000000: 03d9 a29a 67fb 4bb5 0000 0400 0210 0000  ....g.K.........
00000010: 00d6 038a 2b8b 6f4c b5a5 2433 9a31 dbb5  ....+.oL..$3.1..
00000020: 9a03 0400 0000 0100 0000 0420 0000 00bc  ........... ....
```

| Bytes | Meaning |
|---|---|
| `03d9a29a 67fb4bb5` | KDBX signature |
| `0000 0400` | Version 4.0 |
| `02 10000000 d6038a2b…` | Field 2, 16 bytes long: the cipher, here ChaCha20 |

The rest of the header says how to turn the password into a key: Argon2id, 2 rounds, 8 MiB.

## What comes out

```text
$ echo ov-fixture-password | blood run -- fixtures/kdbx4-keepassxc-chacha20.kdbx
KDBX 4.0, 4 entries

Root/Argon2id Login  (2 older)
  Password: ********
  Region: argon2id-field-value
  UserName: harriet

Root/KeePassXC Added  (0 older)
  Password: ********
  URL: https://argon2id.example.test
  UserName: judy

Root/KeePassXC Fixture Entry  (0 older)
  Password: ********
  UserName: fixture

Root/Work/Work Login  (0 older)
  Password: ********
  UserName: ivan
```

Each block is one entry: its group, title and fields. "2 older" means the vault also keeps two earlier versions of that entry. Values the vault marks as protected are shown as `********`.

They really are decrypted. From code you get the value itself:

```blood
let vault = kdbx.open(file, "ov-fixture-password")?
vault.entries[2].value("Title")      // "KeePassXC Fixture Entry"
vault.entries[2].value("Password")   // "synthetic-cli-entry"
```

## Test vaults

There are two sets, both with made-up data. Their passwords are public on purpose, so anyone can run these.

### OxideVault

[OxideVault](https://github.com/rixrix/oxidevault) is a password manager written in Rust. These files come from [its test vaults](https://github.com/rixrix/oxidevault/tree/main/fixtures/kdbx), and KeePassXC wrote the final version of each one. This reader is an experiment and isn't part of OxideVault.

The password for all of them is `ov-fixture-password`.

| File in `fixtures/` | Cipher | Key derivation | Result |
|---|---|---|---|
| `kdbx4-keepassxc-chacha20.kdbx` | ChaCha20 | Argon2id | Opens |
| `kdbx4-aes.kdbx` | AES-256 | AES-KDF | Opens |
| `kdbx4-keepassxc-argon2id.kdbx` | AES-256 | Argon2id | Opens |
| `kdbx4-unicode.kdbx`, with emoji, Arabic and Hebrew | AES-256 | AES-KDF | Opens |
| `kdbx4-keepassxc-twofish.kdbx` | Twofish | Argon2id | `Error.UnsupportedCipher` |
| `kdbx31-minimal.kdbx`, in the older KDBX 3.1 format | AES-256 | AES-KDF | `Error.UnsupportedVersion` |

The output above is from the first one.

### KeePassXC

[KeePassXC](https://keepassxc.org) is a separate password manager that uses the same format.

| File | Password | Cipher | Key derivation | Result |
|---|---|---|---|---|
| `Format400.kdbx` | `t` | ChaCha20 | Argon2d | Opens |
| `keepassxc-sample.kdbx` | `keepassxc-sample` | AES-256 | AES-KDF | Opens |

`keepassxc-sample.kdbx` is in `fixtures/`. It was made for this sample with KeePassXC 2.8.0's command line, and [its output is below](#what-aes-needs-from-blood).

`Format400.kdbx` is one of [KeePassXC's own test files](https://github.com/keepassxreboot/keepassxc/tree/2.7.9/tests/data), and the original KeePass wrote it. It isn't copied here because that project uses a different license, so download it first:

```text
$ curl -fsSL -o /tmp/Format400.kdbx https://raw.githubusercontent.com/keepassxreboot/keepassxc/2.7.9/tests/data/Format400.kdbx
$ echo t | blood run -- /tmp/Format400.kdbx
KDBX 4.0, 1 entry

Format400/Format400  (0 older)
  Format400: ********
  Password: ********
  UserName: Format400
```

Its author named everything `Format400`, including the password and a custom field. The vault also has an attachment, which this reader doesn't list.

## What happens in between

| Step | What it does | Blood API |
|---|---|---|
| 1 | Read the header | `std.bytes.Reader` |
| 2 | Check the header's hash | `std.crypto.sha256`, `ct_eq` |
| 3 | Turn the password into a key | `std.crypto.argon2_into` or `AesKey.encrypt_block` |
| 4 | Check the header's HMAC, which is where a wrong password shows up | `std.crypto.hmac_sha256_verify` |
| 5 | Check the HMAC on every data block, before decrypting any of it | `std.crypto.HmacSha256` |
| 6 | Decrypt | `std.crypto.chacha20_xor` or `AesKey.cbc_decrypt_into` |
| 7 | Unpack | `std.compress.gzip.Decoder` |
| 8 | Read the entries | `xml.Scanner` |
| 9 | Decrypt each protected value a second time | `std.crypto.sha512`, `chacha20_xor` |

After step 7 the vault is XML. This is the third entry above, shortened:

```xml
<Entry>
  <String>
    <Key>Password</Key>
    <Value Protected="True">3Ouu2s5lUzAj0wlb252fUYdgww==</Value>
  </String>
  <String>
    <Key>Title</Key>
    <Value>KeePassXC Fixture Entry</Value>
  </String>
  <String>
    <Key>UserName</Key>
    <Value>fixture</Value>
  </String>
</Entry>
```

The password is still encrypted here. All protected values share one ChaCha20 stream in document order, so step 9 has to decrypt every one, even in old versions it doesn't show. Miss one and every later password comes out as garbage.

## What AES needs from Blood

AES is the default cipher in KeePass and KeePassXC, so without it most real vaults stay closed. `keepassxc-sample.kdbx` was made with KeePassXC 2.8.0. This is the same file, before and after the change.

[The ChaCha20-only version](https://github.com/rixrix/blood-playground/tree/8e87cf6145c3b11174700608a796d16d748db6b5/security/kdbx-reader), on released Blood:

```text
$ echo keepassxc-sample | blood run -- fixtures/keepassxc-sample.kdbx
kdbx: cannot open the vault: Error.UnsupportedCipher
```

This version, with `AesKey`:

```text
$ echo keepassxc-sample | blood run -- fixtures/keepassxc-sample.kdbx
KDBX 4.1, 3 entries

Root/Email/Personal mail  (1 older)
  Password: ********
  URL: https://mail.example.test
  UserName: robin

Root/Shopping/Book shop  (0 older)
  Notes: Free delivery over 20
  Password: ********
  URL: https://books.example.test
  UserName: robin.reads

Root/Work/Build server  (0 older)
  Password: ********
  URL: https://build.example.test
  UserName: ci-robin
```

The reader needs two operations that `std.crypto` doesn't offer publicly:

| Operation | Used for | In Blood |
|---|---|---|
| Decrypt AES-256 blocks (CBC mode) | Opening the vault's contents | Missing. The only AES in `std` is AES-GCM, which needs just the encrypting direction |
| Encrypt single AES-256 blocks | The older AES-KDF key derivation: 1,000,000 rounds in this vault | Requested in [#5126](https://github.com/anomalyco/blood/issues/5126), drafted in [#1271](https://github.com/anomalyco/blood/pull/1271) |

With `AesKey`, using them is short. From [`kdbx.blood`](kdbx.blood):

```blood
// Key derivation: the same two blocks, a million times or more
for _ in 0..rounds {
    k.encrypt_block(mut lo)
    k.encrypt_block(mut hi)
}

// Contents: AES-256-CBC
k.cbc_decrypt_into(iv, data, mut out.slice_mut(0, data.len))
```

[See everything that changed in the reader](https://github.com/rixrix/blood-playground/pull/1/files), or [the addition to Blood itself](https://github.com/rixrix/blood/pull/1/files) (`aes_key.blood` and its tests).

## Run it

Build the changed standard library once, which takes a few minutes, then point Blood at it:

```sh
git clone --depth 1 --branch feat/crypto-aes-key https://github.com/rixrix/blood.git ~/blood-aes
mkdir -p ~/.cache/blood-aes-std
(cd ~/blood-aes && blood build --std-store ~/.cache/blood-aes-std)
export BLOOD_STD_STORE=~/.cache/blood-aes-std
```

Then, from this folder:

```sh
blood test --release
echo keepassxc-sample | blood run -- fixtures/keepassxc-sample.kdbx
```

## When it can't open a file

It stops with a named error and exit code 1. The tables above have the ones for unsupported files, and a wrong password gives `Error.WrongKey`.

A file can also ask for a huge amount of memory or key-derivation work before its password is checked. The reader caps both and stops with `Error.KdfTooCostly`.

## What it supports

| | Works | Refused |
|---|---|---|
| Format | KDBX 4.0, 4.1 | KDBX 3.x |
| Cipher | AES-256, ChaCha20 | Twofish |
| Key derivation | Argon2id, Argon2d, AES-KDF | |

Not supported: key files, attachments and writing.

## How it was checked

- Twelve vaults were compared with KeePassXC's own export: ten AES and two ChaCha20, with 50 entries and 292 fields. Every field matched. They are the six above that open, plus six more from OxideVault.
- The 14 tests also cover wrong passwords, changed bytes, truncated files and the work limits.

To compare one yourself with [KeePassXC](https://keepassxc.org) installed:

```sh
echo keepassxc-sample | keepassxc-cli export -q -f xml fixtures/keepassxc-sample.kdbx
```

Nobody has independently reviewed this code.
