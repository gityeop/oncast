# Contributing to Oncast

Check existing [issues](https://github.com/gityeop/tinycast/issues) and
[pull requests](https://github.com/gityeop/tinycast/pulls) first. For a new feature or a large change,
open an issue before you write code.

Oncast is based on [Tinycast](https://github.com/abue-ammar/tinycast) and is maintained separately.
Report Oncast problems here, not in the Tinycast repository.

## Report a bug

Include your macOS version, Oncast version, steps, what you expected, and what happened. A short
recording helps.

## Set up

- Use macOS 26 or later, full Xcode 26, and XcodeGen.
- Read [FORK.md](FORK.md) for building and signing.
- After editing `project.yml`, run `xcodegen generate` and commit the result.
- Start with [`AGENTS.md`](AGENTS.md) for the project rules and [`docs/`](docs/README.md) for the
  architecture, code style, and each feature.

## Open a pull request

- Branch from `codex/oncast-stable` and open the pull request against it.
- Keep the change focused and explain what it does.
- Pass the checks in [`docs/testing.md`](docs/testing.md#definition-of-done). There is no CI, so run
  them on your Mac.
- For a visual change, include before and after images or a recording.
- For a change that affects memory use, include measurements.
- Update any document your change makes wrong.

## License

Contributions are licensed under the same terms as Oncast, [AGPL-3.0](LICENSE).
