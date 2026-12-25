# Contributing to Warden

Bug reports and small pull requests are welcome. For a larger change, open an issue first and say what you are trying to do, so nobody writes code that does not fit.

## Report a problem

[The bug form](https://github.com/fus3r/warden/issues/new?template=bug.yml) asks for your Warden build, macOS version, and steps. Reports are public: remove conversations, project names, pairing links and complete logs. Report security problems [privately](SECURITY.md).

## Change the code

```sh
git clone https://github.com/fus3r/warden.git
cd warden
swift build
swift test
```

Building the app itself takes one more download; the [development guide](https://warden.readthedocs.io/en/latest/development/) covers it, the other test suites and how to run Warden with sample sessions.

A few rules keep Warden trustworthy:

- Show where a number comes from: reported by the provider, read from a local log, or estimated. If it is not known, say so.
- Never read credentials, and never send conversation content anywhere.
- Back up a provider's settings before changing them, and keep everything that is not Warden's.
- Read logs in bounded parts. They can reach gigabytes.
- Add a test for behavior a user would notice. Parser tests use lines shaped like real logs, with invented content.
