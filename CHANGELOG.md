# Changelog

## [Unreleased]

## [1.1.0] - 2026-12-02

### Added

- An AU PS 1.1.0-draft suite, `au_ps_v110_draft` ("AU PS 1.1.0-draft Test Suite"), alongside `au_ps_v100`. It validates against the registry package `hl7.fhir.au.ps#1.1.0-draft` (which depends on IPS 2.0.1 and AU Core 3.0.0-preview1), with metadata generated from that package in `lib/au_ps_inferno/generated/1.1.0-draft/` and its config in `config.1.1.0-draft.json`.
- Added support for suppressing known, accepted FHIR validator messages (e.g. false positives or unavoidable terminology gaps) via the `SuppressedValidationMessages::LIST` list, applied to every AU PS suite (#38). The list is derived from the AU PS IG's `input/ignoreWarnings.txt` at the `release-1.0.0` tag. It keeps only messages Inferno can emit on a tester's instances (69 entries), and adds the `Bundle.signature.targetFormat` canonicalization MIME type false positive. The Bundle slice conformance error ("The entry resource did not match any of the allowed profiles") is never suppressed.
- A suite tracking the AU PS CI build, `au_ps_ci_build` (a fixed id; the title shows the package version), validated against `hl7.fhir.au.ps#current`. The suite lives only on the long-lived `ci-build` branch; master and gems built from it carry the tooling that generates it but not the suite, and `lib/au_ps_inferno.rb` loads it only when `INFERNO_CI_BUILD_SUITES=true` and the suite file exists. The generator writes the whole suite class from `lib/au_ps_inferno/generator/ci_build_suite_template.rb`. `rake au_ps:ci_build:check|download|refresh[force]` regenerate it, and a daily Refresh CI Build Suite workflow merges master into `ci-build`, regenerates the suite when the CI build's `package.manifest.json` date changes or master moved, runs RuboCop and the unit specs, and pushes the branch only if they pass, never by pull request and never with a force-push. The tooling mirrors the AU Core kit's ci-build suite.

### Changed

- The Refresh CI Build Suite workflow keeps a "CI build refresh failing" issue open while it fails, assigned to KyleOps so a person is notified, and closes it on the next success. Quality Control moves to `actions/checkout@v7`, and RuboCop excludes `vendor/`, where `ruby/setup-ruby` installs gems on the runner. All of this matches the AU Core kit.
- Support several AU PS IG versions side by side. Each version has its own generator config (`config.<key>.json`), its own generated metadata in `lib/au_ps_inferno/generated/<key>/`, and its own suite class with its own `IG_VERSION` constant; `AUPSTestKit::AUPSSuiteDefinition` assembles every version's suite from the shared groups and hands each one its metadata and IG version through Inferno's `config` options. The `au_ps_v100` suite, its ids and its behaviour are unchanged, which a structure snapshot spec now enforces.
- `rake au_ps:generate` (formerly `generator:generate`, still accepted) takes an optional version key and otherwise generates every version. The config, folder and task names follow the AU Core kit's (`config.<key>.json`, `generated/<key>/`).
- The Sync IG Package workflow adds a newly released IG version alongside the existing suites instead of rewriting the current one.

### Fixed

- The `Bundle.signature.targetFormat` canonicalization MIME type suppression also matches a value with whitespace after the semicolon (`application/fhir+json; canonicalization=...`), as the AU PS 1.1.0-draft build writes it in `Bundle-aups-referral-endoconsult-autogen`. Without it, the known validator false positive was reported on that example.
- The section Must Support checks (Mandatory, Recommended and Optional Sections) held every resource of a profile's type in the checked sections to that profile, so the AU PS Smoking Status check also ran on the pregnancy status Observation in the History of Pregnancy section and reported its fixed `code.coding.code` as missing. The Optional Sections test failed on the IG's own `Bundle-aups-referral-endoconsult-curated` and `-autogen` examples for that reason. A profile's check now covers only the entries of the sections that allow it and, for a profile with a fixed code or category (the generated `resources_filters`), only the resources that carry it or claim the profile in `meta.profile`.

### Removed

- `AUPSTestKit::IG_VERSION`. Each suite class now carries its own `IG_VERSION` (for 1.0.0, `AUPSTestKit::AUPSSuitePreview::IG_VERSION`); code that read the global constant fails at load.
- `lib/au_ps_inferno/metadata.yaml` and `composition_metadata.yaml`, now `lib/au_ps_inferno/generated/1.0.0/metadata.yaml` and `composition_metadata.yaml`.

## [1.0.1] - 2026-09-03

- Relax the `inferno_core` dependency from `~> 1.0.6` to `>= 1.0.6`. The tilde pin resolved to `>= 1.0.6, < 1.1.0` and was the only cap on `inferno_core` anywhere in the dependency tree, so it held every host application on 1.0.x. The kit uses only the public validation DSL (`resource_is_valid?`), which is unchanged through 1.4.x.

### Changed

- Split the Composition metadata out of `metadata.yaml` into `composition_metadata.yaml` and read it through `CompositionMetadataManager`, and regenerate the suite against the reworked generator. The generator itself was restructured (`metadata_producer.rb` replaces most of `metadata_manager.rb` and `ig_resources_extractor.rb`), and a workflow now syncs the IG package and regenerates the suite.

### Added

- Warn when `Address.country` on a Patient, Practitioner, RelatedPerson, or Organization resource doesn't match the `au-address` fixed code `"AU"` (e.g. `"Australia"`, `"AUS"`) (#35).
- Warn when the Problems, Allergies, or Medications section uses `Composition.section.emptyReason = nilknown` instead of an explicit negation code on the section's entry resource (e.g. `AllergyIntolerance.code = 716186003 |No known allergy|`), the pattern AU PS prefers over `emptyReason`. This is an advisory warning, not a failure.
- Include the section's narrative (`Composition.section.text`), converted from HTML to Markdown, in the Must Support element population message for each section. The HTML is sanitized first (stripping scripts, styles, and other unsafe or non-display markup, including `img` tags) so untrusted narrative content can't inject anything unsafe into the test report.
- Add a "Bundle Retrieval Method" input to the run test modal so the Bundle Resource, FHIR Server, and Bundle URL fields are shown one at a time instead of all at once (issue #86). Selecting "FHIR Server" now also covers retrieving a Bundle by ID (previously mixed into the Bundle URL fields) and gates the CapabilityStatement tests, since those only make sense against a FHIR server.

### Changed

- Bump the `inferno_core` dependency to `~> 1.4.0` to pick up the `enable_when` input attribute used for the conditional bundle-retrieval fields above.
- Move the "Validate Against" checkbox to the top of the run test modal, above the Bundle Retrieval Method and its conditional fields, so the validation scope is chosen before the acquisition details (issue #86).
- Remove the "Profile URL" input from the $summary generation fields and always request the AU PS Bundle profile. The value was a free-text override of a suite that only ever validates against the AU PS/IPS Bundle profiles, so letting it be blank or point elsewhere didn't serve a real testing purpose and just added a confusing field to the FHIR Server input group (issue #86).

### Fixed

- Select the Australian SNOMED CT edition for validation instead of the validator's International default. The AU terminology server carries only the Australian edition, so the default made every SNOMED lookup fail and caused valid codes to be reported as absent from their value sets. Validating the AU PS `aups-basicsummary` example against `tx.dev.hl7.org.au` drops from 28 warnings and 19 information messages to 8 and 9, and removes a spurious error on the contained Medication's AMT code. Override with the `SNOMED_EDITION` environment variable.

## [1.0.0] - 2026-07-29

First stable release of the AU PS Inferno Test Kit, targeting AU PS Implementation Guide version 1.0.0. This release is functionally identical to 0.2.1; the version bump signals API and behaviour stability rather than new changes.

### Summary of changes since 0.1.0

- Bundle acquisition (pasted, retrieved from the FHIR server, or generated via `$summary`) is reported as its own test case, separate from Bundle Validation, so a failed retrieval no longer reads as a validation failure.
- Each top-level test group validates only the Bundle it acquired itself, using a per-group scratch key, so a Bundle acquired in one group can no longer leak into and be validated by another.
- Tests omit uniformly with one clear reason when a group's Bundle was not provided or acquired, instead of failing, passing vacuously, or skipping with inconsistent messages.
- Direct-URL Bundle retrieval goes through the Inferno HTTP DSL instead of raw `Net::HTTP`, so the request appears in the Requests tab and configured auth headers are honoured.
- The `$summary` acquisition test no longer skips when the server's CapabilityStatement omits the operation's declaration, since AU PS does not require it to be declared.
- The gemspec packages `.tgz`, `.yml` and `.yaml` files under `lib/`, so the Implementation Guide package is included in the built gem.
- The gem publishing workflow verifies the release tag matches the gem version, installs dependencies, and reliably builds and pushes the gem.

## [0.2.1] - 2026-07-21

### Fixed

- The gemspec now packages `.tgz`, `.yml` and `.yaml` files under `lib/`, so the Implementation Guide package is no longer missing from the built gem.

## [0.2.0] - 2026-07-21

### Changed

- Bundle acquisition (pasted, retrieved from the FHIR server, or generated via `$summary`) is now reported as its own test case, separate from Bundle Validation, so a failed retrieval no longer reads as a validation failure.
- Each top-level test group now validates only the Bundle it acquired itself; previously groups shared a single scratch key, so a Bundle acquired in one group could leak into and be validated by another.
- Tests now omit uniformly with one clear reason when a group's Bundle was not provided or acquired, instead of failing, passing vacuously, or skipping with inconsistent messages.
- Retitled acquisition tests to state what is being tested (e.g. "Bundle is retrievable from the FHIR server") rather than the action performed.
- Aligned inconsistent omit-reason wording across the Capability Statement group's tests.

### Fixed

- Direct-URL Bundle retrieval now goes through the Inferno HTTP DSL instead of raw `Net::HTTP`, so the request appears in the Requests tab and configured auth headers are honoured.
- The `$summary` acquisition test no longer skips when the server's CapabilityStatement omits the operation's declaration, since AU PS does not require it to be declared.
- Fixed the gem publishing workflow to verify the release tag matches the gem version, install dependencies, and reliably build and push the gem.
- Renamed the gemspec file to match the gem name and removed the RubyGems MFA requirement.

## [0.1.0] - 2026-07-06

### Added

- Initial release of the AU PS Inferno Test Kit, targeting AU PS Implementation Guide version 1.0.0.
