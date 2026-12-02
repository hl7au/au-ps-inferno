
# AU PS Inferno Test Kit 

This is an [Inferno](https://inferno-framework.github.io/inferno-core/) test kit for the [AU PS Implementation Guide](http://hl7.org.au/fhir/ps/)

**Currently available versions:**
1. [1.0.0](https://hl7.org.au/fhir/ps/1.0.0)
2. [1.1.0-draft](https://hl7.org.au/fhir/ps/1.1.0-draft)

## Use Inferno as a service
You can test your FHIR server using this link [https://inferno.hl7.org.au/test-kits/au-ps](https://inferno.hl7.org.au/test-kits/au-ps/)

## Run Inferno locally via Docker

It is highly recommended that you use Docker to run these tests. This test kit requires at least 10 GB of memory are available to Docker.
1. Clone this repo.
2. Run the setup script to initialize the database

```bash
make setup
```

3. Run project

```bash
make run
```

4. Navigate to http://localhost. The AU PS test suite will be available.

## Suite versions

The kit carries one suite per AU PS IG version, and several versions can be loaded side by side. Each version is made of:

- a generator config in the repository root, `config.<key>.json`, whose `ig` block names the IG package archive and whose `kit.suite_file` names the suite class;
- generated metadata in `lib/au_ps_inferno/generated/<key>/` (`metadata.yaml` for core IG metadata, `composition_metadata.yaml` for Composition-specific metadata);
- a suite class in `lib/au_ps_inferno/suite/` with its own `IG_VERSION` constant, registered in `lib/au_ps_inferno.rb`.

For a released IG the key is the IG version (`1.0.0`). The suite id is derived from the IG version by `AUPSTestKit::SuiteVersion.suite_id_for`: the release digits are joined and a pre-release label is appended in snake case, so `1.0.0` becomes `au_ps_v100`.

All versions share the group and test classes under `lib/au_ps_inferno/suite/`. `AUPSTestKit::AUPSSuiteDefinition` assembles a suite from them and passes the version's metadata path and IG version down to every group and test through Inferno's `config` options, so a shared test reads the metadata of the suite it runs in. Inferno prefixes every group and test id with the id of its suite, so each version's ids are its own.

### Regenerating metadata

```bash
bundle exec rake au_ps:generate          # every released version
bundle exec rake 'au_ps:generate[1.0.0]' # one version
```

The generator reads the version's package archive, writes `lib/au_ps_inferno/generated/<key>/metadata.yaml` and `composition_metadata.yaml`, and sets `IG_VERSION` in that version's suite class to the version declared in the package's `package.json`. Other versions are left untouched. `make generate_and_fix` (used by the [Generate Suite workflow](https://github.com/hl7au/au-ps-inferno/actions/workflows/generate-suite.yaml)) regenerates every version inside Docker and opens a pull request.

### Adding a new IG release

Run the [Sync IG Package workflow](https://github.com/hl7au/au-ps-inferno/actions/workflows/sync-ig-package.yaml) (`scripts/sync_ig_and_generate_suite.rb`). When the FHIR package registry has an AU PS release newer than the newest released version the kit carries, it adds the new release alongside the existing ones: it downloads the package into `lib/au_ps_inferno/igs/`, writes `config.<version>.json`, scaffolds `lib/au_ps_inferno/suite/au_ps_v<digits>.rb`, registers it in `lib/au_ps_inferno.rb`, generates its metadata and opens a pull request. Existing suites, their ids and their sessions are not changed.

The workflow takes the package the registry tags `latest`, which is the newest release, so it does not add a draft or ballot such as `1.1.0-draft`. Add one by hand with the same functions: put the registry package at `lib/au_ps_inferno/igs/hl7.fhir.au.ps-<version>.tgz`, call `scaffold_new_version!` from `scripts/sync_ig_and_generate_suite.rb` with the explicit version, and run `bundle exec rake 'au_ps:generate[<version>]'`.

### The CI build suite

The kit can also carry a suite that tracks the AU PS CI build at https://build.fhir.org/ig/hl7au/au-fhir-ps/ rather than a released version. That suite lives only on the [`ci-build` branch](https://github.com/hl7au/au-ps-inferno/tree/ci-build), as `lib/au_ps_inferno/suite/au_ps_ci_build.rb` and its metadata in `lib/au_ps_inferno/generated/ci-build/`. Master, and gems built from it, carry the tooling that generates it (`config.ci-build.json`, `rakelib/ci_build.rb`, the `au_ps:ci_build` rake tasks and the suite class template in `lib/au_ps_inferno/generator/ci_build_suite_template.rb`) but no CI build suite. The tooling follows the AU Core kit's ci-build suite, so both kits read the same way.

The [Refresh CI Build Suite](https://github.com/hl7au/au-ps-inferno/actions/workflows/refresh-ci-build-suite.yaml) workflow maintains the branch. It runs daily at 19:00 UTC and on demand (with a `force` input): it merges master into `ci-build`, regenerates the suite when the CI build has changed (the date in its `package.manifest.json` differs from the one recorded in the branch's `config.ci-build.json`) or the merge brought in new master commits, runs RuboCop and the unit specs, and pushes the branch only if they pass. The branch is never rebased or force-pushed, so a commit pinned from it stays reachable. A merge conflict fails the run; merge master into `ci-build` by hand once to clear it (a master edit to `config.ci-build.json` is the likely cause). A failing run keeps one issue titled "CI build refresh failing" open, assigned to KyleOps so GitHub notifies a person, and the next successful run closes it.

To use the suite, take the kit from the `ci-build` branch and set `INFERNO_CI_BUILD_SUITES=true`; without the flag, or on master, the suite is not loaded, so environments such as production never show it:

```ruby
gem 'au_ps_inferno', github: 'hl7au/au-ps-inferno', branch: 'ci-build'
```

- Its key is `ci-build`: config `config.ci-build.json` (with a `ci_build` section recording the package and manifest URLs and the package date), metadata `lib/au_ps_inferno/generated/ci-build/`. The generator writes the whole suite class from the template, so edit the template on master, not the class on the branch.
- Its suite id is always `au_ps_ci_build`, whatever the CI package version, so sessions and the places that list the suite by id survive a CI version bump. The title shows the IG package version (for example `AU PS 1.1.0-ci-build Test Suite (tracks the CI build)`), never a version ahead of the IG. A regeneration replaces the suite in place, and it can change test ids, so ci-build sessions started before a refresh may stop rendering.
- Its validator loads `hl7.fhir.au.ps#current`. The HL7 validator resolves `#current` from build.fhir.org itself and refreshes its package cache when the CI build changes; a running validator keeps the IG it already loaded, so after a deployment picks up a new suite, restart its validator. Because `#current` can move ahead of the suite, the CI suite validates bundles against the unversioned AU PS profile canonicals.

```bash
bundle exec rake au_ps:ci_build:check            # has the CI build changed since the suite was generated?
bundle exec rake au_ps:ci_build:download         # fetch package.tgz into lib/au_ps_inferno/igs/ci-build.tgz
bundle exec rake 'au_ps:ci_build:refresh'        # regenerate if the CI build changed
bundle exec rake 'au_ps:ci_build:refresh[force]' # regenerate regardless (make generate_ci_build)
```

A refresh takes the version and date from the downloaded package's own `package.json`, refuses a package that is not a `-ci-build` version, and puts the config back if generation fails. The package is not committed (it is in `.gitignore`, `.dockerignore` and excluded from the gem), so `rake au_ps:generate` without a key skips the CI build, and `rake 'au_ps:generate[ci-build]'` refuses a local package the config does not describe. On master a local refresh is for inspection only: do not commit the generated suite or the updated `config.ci-build.json` there, because the suite belongs on the `ci-build` branch.

## Suppressing Known Validation Messages

Some FHIR validator messages are known false positives or otherwise unavoidable (e.g. gaps in external terminology). These are suppressed via `SuppressedValidationMessages::LIST` in [`lib/au_ps_inferno/suite/suppressed_validation_messages.rb`](lib/au_ps_inferno/suite/suppressed_validation_messages.rb), which the validator's `exclude_message` block in [`lib/au_ps_inferno/suite/au_ps_suite_definition.rb`](lib/au_ps_inferno/suite/au_ps_suite_definition.rb) applies to every AU PS suite (including `au_ps_ci_build`).

Each entry is a hash with:
- `type` — `'error'`, `'warning'`, or `'info'`, matched against the validator message's type.
- `pattern` — a `Regexp` matched against the message text.
- `reason` — a short note documenting why the message is suppressed.

The list is not hand-curated. It is derived from the IG's own suppressed messages, [`input/ignoreWarnings.txt`](https://github.com/hl7au/au-fhir-ps/blob/release-1.0.0/input/ignoreWarnings.txt) at the `release-1.0.0` tag of `hl7au/au-fhir-ps`: one entry per message line, with the `reason` taken from the group header and the IG Publisher `%` wildcard translated to `.*`. Only messages Inferno can emit when validating a tester's instances are kept. IG Publisher build messages, and groups justified only by an IG example, are left out. The header comment of the file lists every group left out and every entry added on top of the source, with the reason for each.

To refresh the list for a new IG release:
1. Diff `input/ignoreWarnings.txt` between the old and new **release** tags (never a ci-build).
2. Apply the added and removed lines to the list, keeping the exclusions recorded in the file header.
3. Update the tag in the file header and in this section.
4. Run `bundle exec rspec spec/unit/suppressed_validation_messages_spec.rb`. It checks every entry and asserts the list against validator output captured for the IG's `Bundle-aups-referral-endoconsult-autogen` example, in [`spec/fixtures/validation_messages/`](spec/fixtures/validation_messages/). Recapture those fixtures when the validator or IG version changes.

Only add an entry beyond the source once the message has been confirmed as a known, acceptable issue against a live Inferno run (see [#38](https://github.com/hl7au/au-ps-inferno/issues/38)). Suppressing a message hides it from test results, so it must not be used to mask real validation failures. In particular, the Bundle slice conformance error "The entry resource did not match any of the allowed profiles" is never suppressed.

## Development workflow
This repository contains both the source code of the tests generator and the generated tests themselves.
Even a small change in the generator source causes a huge amount of changes in the generated tests.
As a result, when a pull request contains both changes in the generator and changes in the generated files,
it is almost impossible to review. 
Furthermore, there is no sense in reviewing the generated files at all, they are just artifacts that this repo produces.
They are placed in the same repo under source control just for simplicity reasons.
So, the development process should look like this.
When you change the source code of the generator and create a pull request, you SHALL NOT add generated tests in this pull request.
Once the code review is done, a person who merged the changes SHALL run the generator and update generated tests.
It may be a direct commit to the master branch. 

## Release management
When we would like to issue a new release, you need to update `VERSION` (the gem version, e.g. `'0.0.2'`) in `lib/au_ps_inferno/version.rb`. The IG version each suite targets is the `IG_VERSION` constant in that suite's class (see [Suite versions](#suite-versions)).

Then you need to create a tag for this version. The tag name should start with `v` and then contain a numeric version like this `v0.0.1`
Once a tag is created, you need to create a GitHub release for this newly published version.
The release creation triggers the pipeline that deploys a new version to the cloud environment.

## Contributing to Inferno and Reporting Issues

1. Discuss an issue in chat.fhir.org
If you have a question, feature request, or proposed change, the best place to start is Zulip i.e. the https://chat.fhir.org/#narrow/stream/179173-australia/topic/Inferno.20Test.20Kit.20feedback.20and.20queries

If you're unable to find an open request, please create a GitHub to:
contribute Test suites or Code to the repository: state your details and the nature of the changes to be contributed
suggest improvements or enhancements to the project

We appreciate your contributions to improving this test suite. **If you encounter any issues or have suggestions for enhancements, please follow the steps below to report them**:

For feedback about a specific hosted test run, use the
[Inferno feedback form](https://inferno.hl7.org.au/feedback/), which can publish
a reviewed report without GitHub sign-in. For kit bugs and test requests, choose
the matching [repository issue form](https://github.com/hl7au/au-ps-inferno/issues/new/choose).

1. **Search for Existing Issues**:
Before submitting a new issue, please check the [Issues section](https://github.com/hl7au/au-ps-inferno/issues) to see if the problem or suggestion has already been reported. If you find an existing issue, you can add your comments or additional information to it.
2. **Open a New Issue:**
If you do not find a similar issue, you can open a [new one](https://github.com/hl7au/au-ps-inferno/issues/new). Click on the New Issue button and provide details, e.g., for a bug report:
```
Title: A brief and descriptive title for the issue.
Description: A detailed description of the issue, including:
1. Steps to reproduce the issue.
2. Expected and actual behavior.
3. Screenshots or another related information (if applicable).
```
3. **Labeling:**
Help us categorize the issue by adding relevant labels (e.g., bug, enhancement, question). This helps us prioritize and address the issues more efficiently.

#### Resolving Issues
To support effective issue resolution, reporters may be engaged in the review process to help confirm that resolutions address their concerns. This can involve notifying the reporter when a fix is implemented and inviting them to validate the solution or provide feedback before the issue is formally closed.

#### Questions?
In addition to reporting issues on GitHub, you can also ask questions or report issues on Zulip (chat.fhir.org).
- Specific topic for HL7 AU Inferno Test Kit feedback and queries: [australia > Inferno Test Kit feedback and queries](https://chat.fhir.org/#narrow/channel/179173-australia/topic/Inferno.20Test.20Kit.20feedback.20and.20queries)
- General: [Inferno channel](https://chat.fhir.org/#narrow/channel/179309-inferno)

## How to Contribute to the HL7 AU Inferno AU PS Test Kit
If you would like to contribute to **hl7au/au-ps-inferno**, here’s how:

### 1. Communicate Before You Start
- Open a [GitHub issue](https://github.com/hl7au/au-ps-inferno/issues) to discuss your plans to help avoid duplication of effort, align and prioritise your contributions.
- Join the fortnightly HL7 AU Infrastructure and Tooling Community Meetings ([register here](https://confluence.hl7.org/display/HAFWG/Infrastructure+and+Tooling+Contact+List)) where we discuss and triage issues. Feel free to add your issue to the [meeting agenda](https://confluence.hl7.org/pages/viewpage.action?pageId=265492851#CommunityMeetingAgendaandMinutes-MeetingDetails) and we'll aim to discuss your issue/ proposed contribution when you are present at the meeting.
- Use Zulip to connect with the team and community asynchronously: 
  - Specific topic for HL7 AU Inferno Test Kit feedback and queries: [australia > Inferno Test Kit feedback and queries](https://chat.fhir.org/#narrow/channel/179173-australia/topic/Inferno.20Test.20Kit.20feedback.20and.20queries)
  - General: [Inferno channel](https://chat.fhir.org/#narrow/channel/179309-inferno)

### 2. Contribute Code
1. Fork this repository.
2. Create a branch and use the GitHub issue number followed by a meaningful description as the branch name for your contribution.
3. Make your contributions/ changes. Please DO NOT add generated tests as instructed in the [Development Workflow](https://github.com/hl7au/au-ps-inferno?tab=readme-ov-file#development-workflow) section of this README.
4. Submit a pull request (PR) for review.
5. Once the PR has been reviewed, feedback addressed collaboratively, and approved (by the designated HL7 AU project facilitator or their delegate - refer to the [HL7 AU Project Registry](https://confluence.hl7.org/display/HA/HL7+Australia+Project+Registry)), it may be merged into the main branch.

## Additional information
1. [Pre-requisites](/docs/pre-requisites.md)
2. [Validator instructions](/docs/validator_instructions.md)
3. [Changelog](CHANGELOG.md)

