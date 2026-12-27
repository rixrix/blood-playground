# Blood playground

Small programs and proofs of concept in [Blood](https://github.com/anomalyco/blood), a new language that compiles to native code and WebAssembly.

These are experiments. Blood is an early pre-alpha and its cryptography is unaudited, so don't use anything here in production or with real secrets.

We use [AgenticFlowX](https://agenticflowx.github.io/), our own workflow for building with coding agents, with [AI coding assistance](AI-DECLARATION.md) from [Anthropic’s Claude Code](https://claude.com/product/claude-code) and, in upcoming work, [OpenAI’s Codex](https://openai.com/codex/). For an example of the workflow, see the [KDBX reader's sprint spec](docs/specs/kdbx-reader/kdbx-reader.md).

## Samples

| Sample | What it shows | Status |
|---|---|---|
| [`security/kdbx-reader`](security/kdbx-reader/) | Opens an encrypted password vault (KDBX, the KeePass format) and lists its entries. Uses Argon2, HMAC, ChaCha20, gzip and XML | Works with Blood 0.0.25. [AES vaults](https://github.com/rixrix/blood-playground/tree/feat/aes-vaults/security/kdbx-reader) need a change to Blood |

[`docs/`](docs/) has the specs and design notes behind them.

Samples are grouped by topic. `security/` is for password vaults, encryption and sign-in.

## Run a sample

[Install Blood](https://github.com/anomalyco/blood#get-started), then:

```sh
git clone https://github.com/rixrix/blood-playground.git
cd blood-playground/security/kdbx-reader
blood test
```

Each sample is a separate Blood package. Its README covers how to run it and what it can't do.

## Add a sample

1. Create it in the folder for its topic, or start a new topic: `blood new cli/my-sample`.
2. Write a short README: what it shows, how to run it, the Blood version you used, and what doesn't work.
3. Run `blood check`, `blood lint` and `blood test` in its folder.
4. If it's more than a quick experiment, add a short AgenticFlowX sprint spec in `docs/specs/my-sample/` and link it from [`docs/`](docs/).
5. Add a row to the table above.

Use made-up data only. If a sample needs a change to Blood itself, put it on a branch and say so in its README.

## License

[MIT](LICENSE)
