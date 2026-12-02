# frozen_string_literal: true

require 'rubygems/package'
require 'zlib'

require_relative '../../support/basic_test/composition_sections_mandatory_fixture_spec_setup'
require_relative '../../../lib/au_ps_inferno/suite_version'

# A section profile's Must Support check applies only to the entries of the sections that allow
# the profile and that fall in the profile's slice. Before, every resource of the profile's type
# in any checked section was held to the profile, so a pregnancy status Observation in the History
# of Pregnancy section failed the AU PS Smoking Status fixed code (code.coding.code) and the
# Optional Sections test failed on the IG's own curated example.
RSpec.describe AUPSTestKit::BasicTestCompositionSectionReadModule do
  include_context 'composition sections by metadata path base'

  let(:test) { find_test(:test_composition_optional_sections) }
  let(:fixture_filename) { 'optional-smokingstatus-and-pregnancy-bundle.json' }
  let(:smoking_status_id) { 'cccccccc-0003-0000-0000-000000000007' }
  let(:pregnancy_status_id) { 'cccccccc-0003-0000-0000-000000000008' }

  # The Must Support report for the smoking status profile, or its "No resources found" warning.
  def smoking_status_messages(outcome)
    outcome[:messages].select do |message|
      message.message.include?('au-ps-smokingstatus') &&
        (message.message.include?('Must Support') || message.message.start_with?('No resources found'))
    end
  end

  def run_with_bundle_hash(bundle_hash)
    bundle = FHIR.from_contents(JSON.generate(bundle_hash))
    result = run(test, {}, scratch_with(bundle))
    { result: result, messages: messages_for(result) }
  end

  def fixture_with_smoking_status
    bundle_hash = load_fixture_bundle_hash(fixture_filename)
    resources = bundle_hash['entry'].map { |entry| entry['resource'] }
    smoking_status = resources.find { |resource| resource['id'] == smoking_status_id }
    yield smoking_status
    bundle_hash
  end

  it 'passes when the Social History smoking status populates every Must Support element' do
    outcome = run_with_fixture_bundle(test, fixture_filename:)

    expect_pass(outcome)
  end

  it 'checks the smoking status profile against the smoking status Observation only' do
    outcome = run_with_fixture_bundle(test, fixture_filename:)
    messages = smoking_status_messages(outcome)

    # A warning, not an error: dataAbsentReason is an optional Must Support element the Observation
    # leaves out because it carries a value.
    expect(messages.map(&:type)).to eq(['warning'])
    expect(messages.first.message).to include(
      "✅ Populated (M): Observation/#{smoking_status_id}: code.coding.code"
    )
    expect(messages.first.message).not_to include(pregnancy_status_id)
    expect(messages.first.message).not_to include('❌')
  end

  it 'checks a smoking status Observation that does not claim the profile, by its fixed code' do
    bundle_hash = fixture_with_smoking_status { |smoking_status| smoking_status.delete('meta') }

    outcome = run_with_bundle_hash(bundle_hash)

    expect_pass(outcome)
    expect(smoking_status_messages(outcome).first.message).to include("Observation/#{smoking_status_id}")
  end

  it 'still fails a smoking status Observation that claims the profile but lacks the fixed code' do
    bundle_hash = fixture_with_smoking_status do |smoking_status|
      smoking_status['code']['coding'].reject! { |coding| coding['system'] == 'http://snomed.info/sct' }
    end

    outcome = run_with_bundle_hash(bundle_hash)
    messages = smoking_status_messages(outcome)

    expect_fail(outcome)
    expect(messages.map(&:type)).to eq(['error'])
    expect(messages.first.message).to include("❌ Missing (M): Observation/#{smoking_status_id}: code.coding.code")
  end

  it 'reports no smoking status when the section holds only Observations outside its slice' do
    bundle_hash = fixture_with_smoking_status do |smoking_status|
      smoking_status.delete('meta')
      smoking_status['code'] = { 'coding' => [{ 'system' => 'http://loinc.org', 'code' => '74013-4' }] }
    end

    outcome = run_with_bundle_hash(bundle_hash)

    expect_pass(outcome)
    expect(smoking_status_messages(outcome).map(&:type)).to eq(['warning'])
    expect(smoking_status_messages(outcome).first.message).to start_with('No resources found')
  end

  context "with the AU PS 1.0.0 IG's own examples and the 1.0.0 suite's metadata" do
    let(:package_path) { File.expand_path('../../../lib/au_ps_inferno/igs/hl7.fhir.au.ps-1.0.0.tgz', __dir__) }

    before do
      configure_test_class_with_metadata_path(test, AUPSTestKit::SuiteVersion.new(key: '1.0.0',
                                                                                  ig_version: '1.0.0').metadata_path)
    end

    def package_example(filename)
      Zlib::GzipReader.open(package_path) do |gzip|
        Gem::Package::TarReader.new(gzip).each do |entry|
          return FHIR.from_contents(entry.read) if entry.full_name == "package/example/#{filename}"
        end
      end
      raise "#{filename} is not in #{package_path}"
    end

    %w[Bundle-aups-referral-endoconsult-curated.json Bundle-aups-referral-endoconsult-autogen.json].each do |example|
      it "passes on #{example}, whose History of Pregnancy section holds a pregnancy status Observation" do
        result = run(test, {}, scratch_with(package_example(example)))

        expect(result.result).to eq('pass'), result.result_message
      end
    end
  end
end
