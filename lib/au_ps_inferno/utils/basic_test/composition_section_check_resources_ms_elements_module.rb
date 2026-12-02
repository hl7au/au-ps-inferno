# frozen_string_literal: true

require_relative '../inferno_suite_generator_compat'
require_relative 'ms_element_status_linking_module'
require 'inferno_suite_generator/test_utils/ms_checker'
module AUPSTestKit
  module BasicTestCompositionSectionReadModule
    # Composition Must Support elements in sections.
    module BasicTestCompositionSectionCheckResourcesMSElementsModule # rubocop:disable Metrics/ModuleLength
      include BasicTestMsElementStatusLinkingModule

      AU_PS_PROFILE_BASE_URL = 'http://hl7.org.au/fhir/ps/StructureDefinition/'

      def check_ms_elements_populated(profile_url, resources, all_present: false)
        profile_metadata = group_metadata_for(profile_url)
        collapsed_elements_statuses(ms_checker_for(profile_metadata).elements_present_statuses(resources, all_present:))
      end

      private

      def collapsed_elements_statuses(elements_statuses)
        to_collapse = parent_paths_to_collapse(elements_statuses)
        elements_statuses.filter do |element|
          next true unless element[:path].include?('.')

          to_collapse.none? do |to_collapse_path|
            element[:path].start_with?("#{to_collapse_path}.")
          end
        end
      end

      def parent_paths_to_collapse(elements_statuses)
        optional_missing_parent_elements(elements_statuses).map { |element| element[:path] }.uniq
      end

      def complex_elements(elements_statuses)
        elements_statuses.filter { |element| element[:path].include?('.') }.map { |element| element[:path] }
      end

      def optional_missing_parent_elements(elements_statuses)
        complex_elements_paths = complex_elements(elements_statuses)
        elements_statuses.filter do |element|
          element[:present] == false &&
            element[:mandatory] == false &&
            !element[:path].include?('.') &&
            complex_elements_paths.any? { |complex_element| complex_element.start_with?(element[:path]) }
        end
      end

      def raw_sections_profiles(sections_codes)
        sections_metadata = metadata_manager.sections_metadata_by_codes(sections_codes)
        sections_metadata.flat_map do |section_metadata|
          section_short = section_metadata[:short]
          section_code = section_metadata[:code]
          section_metadata[:entries].flat_map do |entry_metadata|
            entry_metadata[:profiles].map do |profile|
              {
                profile: profile,
                section_short: section_short,
                section_code: section_code
              }
            end
          end
        end
      end

      # One entry per AU PS profile, labelled with the first section that allows it and carrying
      # every section among +sections_codes+ whose entries may hold it (+:section_codes+).
      def sections_profiles(sections_codes)
        profiles = {}
        raw_sections_profiles(sections_codes).each do |profile|
          _, profile_url = profile[:profile].split('|', 2)
          next unless profile_url.present? && profile_url.start_with?(AU_PS_PROFILE_BASE_URL)

          if profiles.key?(profile_url)
            profiles[profile_url][:section_codes] |= [profile[:section_code]]
          else
            profiles[profile_url] = profile.merge(section_codes: [profile[:section_code]])
          end
        end
        profiles.values
      end

      # The resources a profile's Must Support check applies to: entries of the sections that
      # allow the profile, of the profile's resource type, and in the profile's entry slice.
      # Without the section and slice scoping, every Observation in the checked sections (a
      # pregnancy status, say) was held to the AU PS Smoking Status profile's fixed code.
      def resources_for_profile(section_profile, bundle_resource, resource_type, profile_url)
        filters = metadata_manager.resource_filters_for(section_profile[:profile])

        section_entry_resources(section_profile[:section_codes], bundle_resource).filter do |resource|
          resource.resourceType == resource_type && in_profile_slice?(resource, profile_url, filters)
        end
      end

      def section_entry_resources(section_codes, bundle_resource)
        entry_references = bundle_resource.composition_resource.entry_references_by_codes(section_codes)
        bundle_resource.resources_by_references(entry_references)
      end

      # A resource is in the profile's slice when it claims the profile in +meta.profile+ or
      # matches every filter the generator recorded for the profile (the slice's fixed codes,
      # from +resources_filters+ in composition_metadata.yaml). A profile without filters takes
      # every resource of its type.
      def in_profile_slice?(resource, profile_url, filters)
        return true if filters.blank?

        claims_profile?(resource, profile_url) || filters.all? { |filter| matches_filter?(resource, filter) }
      end

      def claims_profile?(resource, profile_url)
        Array(resource.meta&.profile).any? { |claimed| claimed.to_s.split('|').first == profile_url }
      end

      def matches_filter?(resource, filter)
        expected = Array(filter['value'] || filter[:value]).map(&:to_s)
        resolve_path(resource, filter['path'] || filter[:path]).any? { |value| expected.include?(value.to_s) }
      end

      def result_has?(results, result_type)
        results.any? { |result| result == result_type }
      end

      def results_error?(results)
        result_has?(results, 'error')
      end

      def check_ms_elements_populated_against_profiles(sections_profiles, bundle_resource, all_present: false)
        sections_profiles.map { |profile| process_profile(profile, bundle_resource, all_present:) }
      end

      def normalize_resource_type_and_profile(profile)
        parts = profile.split('|')
        raise StandardError, 'Profile is not in the correct format' if parts.length < 2

        {
          resource_type: parts[0],
          profile_url: parts[1]
        }
      end

      def msg_line(title, text)
        "**#{title}**: #{text}"
      end

      def ms_checker_for(profile_metadata, section_context = nil)
        InfernoSuiteGenerator::MSChecker.new(profile_metadata, ms_checker_message_config(section_context))
      end

      def build_ms_outcome(profile_metadata, resources, section_context = nil, all_present: false)
        ms_helper = ms_checker_for(profile_metadata, section_context)
        ms_checks_results = check_ms_elements_populated(profile_metadata.profile_url, resources, all_present:)
        message = ms_helper.build_report_message(profile_metadata, ms_checks_results)

        {
          status: ms_helper.calculate_elements_status_message_level(ms_checks_results),
          message: linked_ms_report_message(message, ms_checks_results, resources.first)
        }
      end

      def process_profile(section_profile, bundle_resource, all_present: false)
        profile_info_str, filtered_resources, _, profile_url =
          build_profile_context(section_profile, bundle_resource)
        return report_missing_resources(profile_info_str) if filtered_resources.blank?

        profile_metadata = group_metadata_for(profile_url)
        outcome = build_ms_outcome(profile_metadata, filtered_resources, section_profile, all_present:)
        add_message(outcome[:status], outcome[:message].join("\n\n"))

        outcome[:status]
      end

      def build_profile_context(section_profile, bundle_resource)
        resource_type_and_profile = normalize_resource_type_and_profile(section_profile[:profile])
        resource_type, profile_url = resource_type_and_profile.values_at(:resource_type, :profile_url)
        profile_info_str = msg_line('Profile', "#{resource_type} — #{profile_url}")
        filtered_resources = resources_for_profile(section_profile, bundle_resource, resource_type, profile_url)

        [profile_info_str, filtered_resources, resource_type, profile_url]
      end

      def group_metadata_for(profile_url)
        resource_metadata_raw = metadata_manager.group_metadata_by_profile_url(profile_url)
        InfernoSuiteGenerator::Generator::GroupMetadata.new(resource_metadata_raw)
      end

      def report_missing_resources(profile_info_str)
        full_message_data = [
          'No resources found',
          profile_info_str
        ]
        add_message('warning', full_message_data.join("\n\n"))
        nil
      end

      def section_context_label(section_context)
        short = section_context[:section_short]
        code = section_context[:section_code]
        short.present? ? "#{short} (#{code})" : code.to_s
      end

      def ms_checker_message_config(section_context)
        return {} if section_context.blank?

        section_label = section_context_label(section_context)

        {
          'mandatory_error_message' =>
            inject_section_into_ms_message(InfernoSuiteGenerator::MSChecker::MANDATORY_ERROR_MS_MESSAGE, section_label),
          'optional_warning_message' =>
            inject_section_into_ms_message(InfernoSuiteGenerator::MSChecker::OPTIONAL_MS_WARNING_MESSAGE,
                                           section_label),
          'okay_message' =>
            inject_section_into_ms_message(InfernoSuiteGenerator::MSChecker::MS_OKAY_MESSAGE, section_label)
        }
      end

      def inject_section_into_ms_message(message, section_label)
        message.sub('.', " in the #{section_label} section.")
      end

      def composition_section_check_ms_pass?(sections_codes:, bundle_resource:, all_present: false)
        results = check_ms_elements_populated_against_profiles(sections_profiles(sections_codes), bundle_resource,
                                                               all_present:)
        !results_error?(results)
      end
    end
  end
end
