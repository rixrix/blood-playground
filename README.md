# Blood playground

Small programs and proofs of concept in [Blood](https://github.com/anomalyco/blood), a new language that compiles to native code and WebAssembly.

These are experiments. Blood is an early pre-alpha and its cryptography is unaudited, so don't use anything here in production or with real secrets.

We use [AgenticFlowX](https://agenticflowx.github.io/), our own workflow for building with coding agents, with [AI coding assistance](AI-DECLARATION.md) from [Anthropic’s Claude Code](https://claude.com/product/claude-code) and, in upcoming work, [OpenAI’s Codex](https://openai.com/codex/). For an example of the workflow, see the [KDBX reader's sprint spec](docs/specs/kdbx-reader/kdbx-reader.md).

## Samples

| Sample | What it shows | Status |
|---|---|---|
| [`security/kdbx-reader`](security/kdbx-reader/) | Opens an encrypted password vault (KDBX, the KeePass format) and lists its entries. Uses Argon2, HMAC, AES, ChaCha20, gzip and XML | Needs [a small change to Blood](https://github.com/rixrix/blood/pull/1). [The ChaCha20-only version](https://github.com/rixrix/blood-playground/tree/8e87cf6145c3b11174700608a796d16d748db6b5/security/kdbx-reader) runs on Blood 0.0.25 |

[`docs/`](docs/) has the specs and design notes behind them.

Samples are grouped by topic. `security/` is for password vaults, encryption and sign-in.

## Run a sample

[Install Blood](https://github.com/anomalyco/blood#get-started) and clone this repository:

```sh
git clone https://github.com/rixrix/blood-playground.git
```

Each sample is a separate Blood package. Follow its README, which covers any extra setup, how to run it and what it can't do.

## Add a sample

1. Create it in the folder for its topic, or start a new topic: `blood new cli/my-sample`.
2. Write a short README: what it shows, how to run it, the Blood version you used, and what doesn't work.
3. Run `scripts/check.sh`. It finds the new sample by its `package.blood`.
4. If it's more than a quick experiment, add a short AgenticFlowX sprint spec in `docs/specs/my-sample/` and link it from [`docs/`](docs/).
5. Add a row to the table above.

Use made-up data only. If a sample needs a change to Blood itself, say so in its README and the table above, with the setup steps. Then put the name of its standard library folder under `~/.cache` in a `.std-store` file, as `kdbx-reader` does, so the checks can find it.

## Checks and commits

Install [rumdl](https://github.com/rvben/rumdl) for Markdown, then turn on the Git hooks once per clone:

```sh
git config core.hooksPath .githooks
```

| When | What runs |
|---|---|
| Commit | `scripts/check.sh --quick`: formatting, Markdown, `blood check` and `blood lint` |
| Commit message | `scripts/commit-title.sh`: the title rules below |
| Push | `scripts/check.sh`: all of the above, plus every sample's tests |

`scripts/check.sh --fix` corrects formatting. Blood has no formatter yet, so its source files are only checked for trailing spaces, tabs and line endings.

Commits are a single [Conventional Commits](https://www.conventionalcommits.org) title of up to 72 characters, with no body or trailers:

```text
feat(kdbx-reader): open key files
docs: explain the setup
```

## License

[MIT](LICENSE)
