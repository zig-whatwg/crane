# Contributing to Crane

Crane takes bug reports and feature requests through
[GitHub Discussions](https://github.com/crane-casa/crane/discussions). The
Crane team opens the issues, and Crane does not accept pull requests.

## Report a bug or a crash

1. **Search first.** Look through the
   [discussions](https://github.com/crane-casa/crane/discussions) and the
   [issues](https://github.com/crane-casa/crane/issues?q=is%3Aissue), open
   and closed, for the same bug.
   - **A matching discussion or open issue:** do not start a new
     discussion. Add what you know to that discussion: your version, your
     operating system, a smaller reproduction, or a crash report it does not
     have yet.
   - **A matching closed issue:** read why it was closed. *Not planned*
     means Crane will not change it. *Fixed* means it is in the release named
     on the issue, or in the [nightlies](README.md#install) when no release
     has it yet: upgrade, or try a nightly.
2. **Nothing matches: start a discussion** in
   [Bug reports](https://github.com/crane-casa/crane/discussions/categories/bug-reports).
   Its form asks for:
   - what `crane --version` prints;
   - your operating system and architecture;
   - what happened, and what you expected;
   - the smallest reproduction: a command line, a page (a URL, or the HTML
     inline), a CDP or MCP message sequence, or a C API call.
3. **A crash?** Crane prints a crash banner to stderr. Paste it whole, from
   its first line of `=` to its last. If nothing kept stderr (an MCP
   client's, for one), paste the crash's entry from the crash log instead
   ([Crash reports](README.md#crash-reports)). The banner holds no personal
   data. Its last block has instructions for an AI agent, which follows this
   same workflow.

## Request a feature

Search the same way. If nothing matches, start a discussion in
[Ideas](https://github.com/crane-casa/crane/discussions/categories/ideas):
say what you want Crane to do, with a link to its specification where it has
one, and which page, framework, test suite or agent workflow needs it.

## What happens next

- The Crane team reads every discussion in those two categories.
- When a report is confirmed or a feature is planned, the team opens an
  issue, links it from your discussion, and links your discussion from the
  issue. The issue tracks the work. The discussion stays the place to add
  more information.
- When the issue closes, the commit that fixed it names it, and the
  [changelog](CHANGELOG.md) and the release notes list it.

## Pull requests

Crane does not accept pull requests. Pull requests are turned off on this
repository. If you have a fix in mind, describe it in your discussion; the
Crane team writes and tests every change, in the way [`AGENTS.md`](AGENTS.md)
sets out.

## Security vulnerabilities

Never post a vulnerability in a discussion or an issue. Report it privately
through a
[security advisory](https://github.com/crane-casa/crane/security/advisories/new);
[`SECURITY.md`](SECURITY.md) says what to include and what to expect.

## How Crane is built

[`AGENTS.md`](AGENTS.md) is the rulebook for the people and agents who work
on Crane. In short: each spec algorithm is implemented step by step, a
failing test comes first, there are no leaks, and nobody edits a generated
file by hand. [`README.md`](README.md) explains how to build Crane and run
its tests.

## License

Crane is MIT-licensed ([`LICENSE`](LICENSE)).
