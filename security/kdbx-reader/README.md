# KDBX reader

Opens an encrypted password vault and lists what's inside, in about 500 lines of Blood with no FFI.

KDBX is the file format used by KeePass and compatible password managers. It makes a good test for a young language: one small file needs key derivation, HMAC, a cipher, gzip, binary parsing and XML, and a single wrong byte anywhere means nothing opens.

The [sprint spec](../../docs/specs/kdbx-reader/kdbx-reader.md) has the requirements, design decisions and open questions.

Written for Blood 0.0.25. **Test vaults only:** Blood is pre-alpha, its cryptography is unaudited, and this reader doesn't wipe decrypted entries from memory.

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

| File in `fixtures/` | Cipher | Key derivation | Result on this branch |
|---|---|---|---|
| `kdbx4-keepassxc-chacha20.kdbx` | ChaCha20 | Argon2id | Opens |
| `kdbx4-aes.kdbx` | AES-256 | AES-KDF | `Error.UnsupportedCipher` |
| `kdbx4-keepassxc-argon2id.kdbx` | AES-256 | Argon2id | `Error.UnsupportedCipher` |
| `kdbx4-keepassxc-twofish.kdbx` | Twofish | Argon2id | `Error.UnsupportedCipher` |
| `kdbx31-minimal.kdbx`, in the older KDBX 3.1 format | AES-256 | AES-KDF | `Error.UnsupportedVersion` |

The output above is from the first one.

### KeePassXC

[KeePassXC](https://keepassxc.org) is a separate password manager that uses the same format.

| File | Password | Cipher | Key derivation | Result on this branch |
|---|---|---|---|---|
| `Format400.kdbx` | `t` | ChaCha20 | Argon2d | Opens |
| `keepassxc-sample.kdbx` | `keepassxc-sample` | AES-256 | AES-KDF | `Error.UnsupportedCipher` |

`keepassxc-sample.kdbx` is in `fixtures/`. It was made for this sample with KeePassXC 2.8.0's command line:

```text
$ echo keepassxc-sample | blood run -- fixtures/keepassxc-sample.kdbx
kdbx: cannot open the vault: Error.UnsupportedCipher
```

It needs AES, which released Blood can't do yet. [See it open on the AES branch](https://github.com/rixrix/blood-playground/tree/feat/aes-vaults/security/kdbx-reader#what-aes-needs-from-blood).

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
| 3 | Turn the password into a key | `std.crypto.argon2_into` |
| 4 | Check the header's HMAC, which is where a wrong password shows up | `std.crypto.hmac_sha256_verify` |
| 5 | Check the HMAC on every data block, before decrypting any of it | `std.crypto.HmacSha256` |
| 6 | Decrypt | `std.crypto.chacha20_xor` |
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

## Run it

```sh
blood test --release
echo ov-fixture-password | blood run -- fixtures/kdbx4-keepassxc-chacha20.kdbx
```

## When it can't open a file

It stops with a named error and exit code 1. The tables above have the ones for unsupported files, and a wrong password gives `Error.WrongKey`.

A file can also ask for a huge amount of memory or key-derivation work before its password is checked. The reader caps both and stops with `Error.KdfTooCostly`.

## What it supports

| | Works | Refused |
|---|---|---|
| Format | KDBX 4.0 (4.1 is accepted but untested on this branch) | KDBX 3.x |
| Cipher | ChaCha20 | AES-256, Twofish |
| Key derivation | Argon2id, Argon2d | AES-KDF |

AES is refused because Blood has no public AES block cipher. The [`feat/aes-vaults` branch](https://github.com/rixrix/blood-playground/tree/feat/aes-vaults/security/kdbx-reader) shows it working with a small addition to Blood.

Not supported: key files, attachments and writing. Windows line endings in notes are kept as they are, where the XML standard says to convert them.

## How it was checked

- Both vaults that open were compared with KeePassXC's own export, and every field matched.
- The 8 tests also cover wrong passwords, changed bytes, truncated files and the work limits.

To compare one yourself with [KeePassXC](https://keepassxc.org) installed:

```sh
echo ov-fixture-password | keepassxc-cli export -q -f xml fixtures/kdbx4-keepassxc-chacha20.kdbx
```

Nobody has independently reviewed this code.
