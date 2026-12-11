# Contributing to Shine Whale

[@FelipeBarrosCode](https://github.com/FelipeBarrosCode) owns and maintains
Shine Whale. You don't need write access to contribute: if you have access
to the repository, fork it, create a branch from `dev`, and open a pull
request against `dev`. The maintainer reviews and merges changes.

`dev` is the only branch that accepts contributions. `main` is the release
branch: only a pull request opened by `FelipeBarrosCode` from this
repository's own `dev` branch can merge into `main`. The published container
image is built from `main`. If a contribution PR is opened against `main`,
GitHub Actions closes it; change its base to `dev` and reopen it.

## Propose a change

- For a bug, [open an issue](https://github.com/FelipeBarrosCode/shine-whale/issues/new)
  with the Shine Whale image tag, host OS, steps to reproduce, and what you
  expected. For streaming issues, include the GPU, driver version, and
  Moonlight version. Redact credentials, relay private keys, and pairing PINs.
- For a substantial change, open an issue first so the approach can be
  discussed before you invest time in an implementation.
- In your pull request, explain what changed, how you verified it, and whether
  you tested on an NVIDIA host. If you update a pinned artifact, include its
  source, build instructions, and checksum together.

## Check your change

From the repository root:

```sh
(cd artifacts/linux-x86_64 && sha256sum -c SHA256SUMS)
python3 -B -m unittest discover -s bootstrap -p 'test_*.py'
for script in scripts/*.sh; do bash -n "$script" || exit; done
```

GitHub Actions builds the Ubuntu image and runs smoke checks without a GPU.
If your change affects capture, audio, or input, describe any end-to-end
testing you did on an NVIDIA host. See the [README](README.md) for setup and
[SOURCES.md](SOURCES.md) for artifact provenance.
