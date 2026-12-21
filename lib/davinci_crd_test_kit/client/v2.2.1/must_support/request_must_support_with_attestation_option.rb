require_relative '../../../cross_suite/hook_request_resource_extraction'
require_relative '../../../cross_suite/profile_metadata'
require_relative '../../../cross_suite/must_support_slice_matching'
require_relative '../../../cross_suite/tags'
require_relative '../client_urls'
require_relative 'request_must_support_scope'

module DaVinciCRDTestKit
  module V221
    # Checks that the CRD profiles within a given scope were observed in the hook requests made
    # by the CRD client, and that every must support element on them was populated on at least one
    # instance. Anything not observed falls back to a tester attestation.
    class RequestMustSupportWithAttestationOption < Inferno::Test
      include HookRequestResourceExtraction
      include ClientURLs
      include RequestMustSupportScope

      id :crd_v221_request_must_support_with_attestation_option

      MISMATCH_KINDS = [:invoked_hook_type, :unexpected_type].freeze

      # The type matters: Inferno parses a checkbox input's stored JSON into an array, and without
      # it the raw string arrives instead.
      input :order_types_supported, optional: true, type: 'checkbox'
      input :supporting_types_supported, optional: true, type: 'checkbox'

      output :attest_true_url
      output :attest_false_url

      class << self
        def build_description(options)
          sections = options[:profiles].map do |profile|
            metadata = metadata_for(options[:ig_version], profile)
            multiple_profiles = profile[:profile_keys].length > 1

            "### #{profile_links(options[:ig_version], profile)}\n\n#{multiple_profiles_note if multiple_profiles}" \
              "#{element_list(metadata)}#{choice_section(metadata)}"
          end

          "#{description_intro}\n\n#{sections.join("\n\n")}"
        end

        def element_list(metadata)
          (metadata.must_support_strings - choice_paths(metadata))
            .map { |element| "- `#{element}`" }.join("\n")
        end

        def choice_paths(metadata)
          Array(metadata.must_supports[:choices]).flat_map { |choice| choice_locations(choice) }
        end

        # A choice lists its locations as element paths or, for slices, as slice ids.
        def choice_locations(choice)
          Array(choice[:paths]) +
            Array(choice[:slice_names]).map { |slice_id| Inferno::DSL::MustSupportStrings.without_resource_type(slice_id) }
        end

        def choice_section(metadata)
          choices = Array(metadata.must_supports[:choices])
          return '' if choices.blank?

          "\n\n#{choice_note}#{choices.map { |choice| choice_entry(choice) }.join("\n\n")}"
        end

        def choice_entry(choice)
          locations = choice_locations(choice).map { |path| "  - `#{path}`" }.join("\n")

          "- `#{choice[:element]}`, on any one of:\n#{locations}"
        end

        def choice_note
          <<~NOTE
            #### Timing

            The CRD Timing elements below appear in more than one place on this profile. Each only
            needs to be demonstrated in one of the locations listed under it.

          NOTE
        end

        def multiple_profiles_note
          <<~NOTE
            The elements below are drawn from both appointment profiles, and each may be demonstrated on
            an instance of either of them. A CRD client that supports only one of these profiles can
            attest to non-support of the related elements.
          NOTE
        end

        # Each of the profile's names, linked to its page in the IG.
        def profile_links(ig_version, profile)
          profile[:profile_keys].map do |key|
            metadata = ProfileMetadata.for(ig_version, key)
            "[#{metadata.profile_name}](#{profile_page_url(metadata)})"
          end.to_sentence(two_words_connector: ' or ', last_word_connector: ', or ')
        end

        def profile_page_url(metadata)
          ig_base, structure_definition = metadata.profile_url.split('/StructureDefinition/')

          "#{ig_base}/#{metadata.profile_version}/en/StructureDefinition-#{structure_definition}.html"
        end

        def description_intro
          <<~INTRO
            The CRD IG [requires](https://hl7.org/fhir/us/davinci-crd/2.2.1/en/conformance.html#ci-c-conf-3)
            that when a client "maintains a mustSupport data element and surfaces it to users, then it
            SHALL be exposed in their FHIR interface when the data exists and privacy constraints permit."

            During this test, Inferno will verify that all must support elements defined in the
            profile(s) listed below are demonstrated within hook requests made during this session.
            This check may vacuously pass if the tester has attested via the inputs that this resource type
            is not supported by the CRD client. If no instances of the tested resource type were observed, the
            test skips unless the tester indicated that the CRD client does not support the resource type.

            If any must support elements are not demonstrated, the tester will have the option to attest
            that these elements are not supported by the CRD client or surfaced to its users. Testers
            are not required to show evidence that a given element is not supported. However, for elements
            that are supported, testers must set up scenarios in which the "data exists and privacy constraints
            permit" Inferno to view the must support information.

            Inferno will consider resources present within the `context` and `prefetch` elements of all hook
            requests made during the latest run of each "Hooks" subgroup and the "Additional Hook
            Invocations" group, but not any made within the "Scenarios"
            subgroups. If any of the considered groups are re-run, then requests made during prior runs will
            no longer be considered and must support elements demonstrated only during that prior run must
            be re-demonstrated on the new run or a subsequent one.

            For additional details on this test, see the [Client Must Support Tests](https://github.com/inferno-framework/davinci-crd-test-kit/wiki/Client-Must-Support)
            page and specifically the [Requests](https://github.com/inferno-framework/davinci-crd-test-kit/wiki/Client-Must-Support#requests)
            section in the CRD Test Kit wiki.
          INTRO
        end

        def metadata_for(ig_version, profile)
          ProfileMetadata.merged(ig_version, profile[:profile_keys])
        end

        def title_for(metadata, profile)
          profile[:title] || metadata.profile_name
        end
      end

      # Every must support test in this group reads the same pooled requests, so the extraction is
      # kept in scratch, which persists across test instances. The request ids it was built from are
      # stored alongside it, since a tester can send more hook requests and re-run the group.
      def extraction
        request_ids = must_support_requests.map(&:id)
        cached = scratch[:must_support_extraction]
        return cached if cached && cached[:request_ids] == request_ids

        scratch[:must_support_extraction] = { request_ids:, **extract(must_support_requests) }
      end

      # The resources of each type, and the ids of the requests that carried them, so that each test
      # can associate just the requests holding the types it checks.
      def extract(requests)
        requests.each_with_object({ resources_by_type: {}, request_ids_by_type: {} }) do |request, extracted|
          fhir_resources_by_type([request]).each do |resource_type, resources|
            (extracted[:resources_by_type][resource_type] ||= []).concat(resources)
            (extracted[:request_ids_by_type][resource_type] ||= []) << request.id
          end
        end
      end

      def resources_by_type
        extraction[:resources_by_type]
      end

      def relevant_requests
        request_ids = profile_resource_types.flat_map do |resource_type|
          Array(extraction[:request_ids_by_type][resource_type])
        end
        must_support_requests.select { |request| request_ids.include?(request.id) }
      end

      def ig_version
        config.options[:ig_version]
      end

      def invoked_requiring_hooks(resource_type)
        Array(requiring_hooks(resource_type)).select { |hook_tag| hook_invoked?(hook_tag) }
      end

      def required_by_invoked_hook?(resource_type)
        invoked_requiring_hooks(resource_type).present?
      end

      def requiring_hooks(resource_type)
        ClientCrossHookMustSupportGroup::REQUIRING_HOOKS[resource_type]
      end

      # The pooled requests carry their tags, so a hook's invocation is read from them rather than
      # with another query.
      def hook_invoked?(hook_tag)
        must_support_requests.any? { |request| request.tags.include?(hook_tag) }
      end

      # Only a type the tester declared unsupported contradicts what they said.
      def declared_type_mismatch(resource_type, resources)
        return :invoked_hook_type if declared_unsupported?(resource_type) && required_by_invoked_hook?(resource_type)
        return :unexpected_type if resources.present? && declared_unsupported?(resource_type)

        :missing_type if resources.blank? && expected?(resource_type)
      end

      # One entry per profile: a mismatch with what the tester declared, or the must support
      # elements that were and were not observed on the resources of its type.
      def gather_assessments
        config.options[:profiles].filter_map do |profile|
          metadata = self.class.metadata_for(ig_version, profile)
          title = self.class.title_for(metadata, profile)
          resource_type = profile[:resource_type]
          resources = resources_by_type[resource_type] || []

          mismatch = declared_type_mismatch(resource_type, resources)
          next { kind: mismatch, title:, resource_type:, count: resources.length } if mismatch

          # The must support assessment returns nil rather than the full list when handed no
          # resources, so an absent resource type has to be caught before calling it.
          next if resources.blank?

          missing = MustSupportLogic.new.perform_must_support_test_with_metadata(
            resources, metadata, debug_metadata: config.options[:debug_must_support_metadata]
          )

          { kind: :unobserved_elements, title:, resource_type:, count: resources.length, missing:,
            observed: observed_elements(metadata, missing),
            profile_links: self.class.profile_links(ig_version, profile) }
        end
      end

      def select_unobserved(assessments)
        assessments.reject { |entry| entry[:kind] == :unobserved_elements && entry[:missing].blank? }
      end

      # A choice is met by populating any one of its locations, so the locations that were left
      # empty are not reported as observed. Instead the choice itself is listed once it is met,
      # which is when none of its locations is reported missing.
      def observed_elements(metadata, missing)
        choices = Array(metadata.must_supports[:choices])
        met_choices = choices.reject { |choice| self.class.choice_locations(choice).intersect?(missing) }

        (metadata.must_support_strings - missing - self.class.choice_paths(metadata)).map { |element| "`#{element}`" } +
          met_choices.map { |choice| "`#{choice[:element]}` (on one of its locations)" }
      end

      # What the tester declared unsupported must not turn up, nor may a hook that carries it be
      # invoked.
      def check_declared_types(unobserved)
        mismatched = unobserved.select { |entry| MISMATCH_KINDS.include?(entry[:kind]) }

        assert mismatched.blank?, mismatched.map { |entry| declared_type_message(entry) }.join(' ')
      end

      # A type the tester said is supported but that was never observed leaves its elements unchecked,
      # so the test skips rather than asking for an attestation about them.
      def check_missing_types(unobserved)
        missing = unobserved.select { |entry| entry[:kind] == :missing_type }

        skip_if missing.present?, missing.map { |entry| missing_type_message(entry[:resource_type]) }.join(' ')
      end

      def declared_type_message(entry)
        if entry[:kind] == :invoked_hook_type
          "The CRD client invoked the #{hook_list(invoked_requiring_hooks(entry[:resource_type]))} hook(s), " \
            "which are expected to include the `#{entry[:resource_type]}` resource type, but " \
            "#{DECLARED_UNSUPPORTED_REASON}."
        else
          "Observed #{entry[:count]} `#{entry[:resource_type]}` instance(s) in the hook requests made by the " \
            "CRD client, but #{DECLARED_UNSUPPORTED_REASON}."
        end
      end

      def hook_list(hook_tags)
        hook_tags.map { |hook_tag| "`#{hook_tag}`" }.to_sentence
      end

      # A type that was neither observed nor expected passes without the tester having to say
      # anything, so the message says why rather than claiming its elements were seen.
      def pass_message
        vacuous = config.options[:profiles].map { |profile| profile[:resource_type] }
          .reject { |resource_type| resources_by_type[resource_type].present? }
        return 'All must support elements were observed.' if vacuous.blank?

        "No instances of #{vacuous.to_sentence} observed, and none expected: " \
          "#{DECLARED_UNSUPPORTED_REASON}."
      end

      # For each profile, how much was examined, then the elements observed and those left for the
      # tester to attest to.
      def log_info_messages(assessments)
        assessments.each do |entry|
          next unless entry[:kind] == :unobserved_elements

          add_message('info',
                      "Observed #{entry[:count]} #{entry[:resource_type]} instance(s) across " \
                      "#{must_support_requests.length} hook request(s).")
          if entry[:observed].present?
            log_element_list('Observed must support elements', entry, entry[:observed])
          else
            add_message('info', "No must support elements observed for #{entry[:title]}.")
          end
          log_element_list('Unobserved must support elements covered by the attestation', entry,
                           entry[:missing].map { |element| "`#{element}`" })
        end
      end

      def log_element_list(heading, entry, elements)
        return if elements.blank?

        add_message('info', "#{heading} for #{entry[:title]}: #{elements.join(', ')}")
      end

      def attestation_message(unobserved, attest_true_url, attest_false_url)
        <<~MESSAGE
          **Must Support Attestation**:

          #{unobserved.map { |entry| attestation_section(entry) }.join("\n\n")}

          [Click here](#{attest_true_url}) if the above statement is **true**.

          [Click here](#{attest_false_url}) if the above statement is **false**.
        MESSAGE
      end

      def attestation_section(entry)
        <<~SECTION.chomp
          Inferno observed #{entry[:count]} `#{entry[:resource_type]}` instance(s) in the hook requests
          made by the CRD client, but the following #{entry[:profile_links]} must support elements were not
          observed on any of them#{nutrition_order_schedule_note if entry[:resource_type] == 'NutritionOrder'}:

          #{entry[:missing].map { |element| "- `#{element}`" }.join("\n")}

          I attest that the CRD client either does not capture or does not surface to its users the data represented by the elements in the list above.
        SECTION
      end

      def nutrition_order_schedule_note
        ' (NOTE - `schedule` subelements from the [CRD Timing data type profile]' \
          '(https://hl7.org/fhir/us/davinci-crd/2.2.1/en/StructureDefinition-profile-timing.html) ' \
          'appear under elements `enteralFormula.administration`, `oralDiet`, and `supplement` ' \
          'but only have to be demonstrated under one of them)'
      end

      run do
        skip_if must_support_requests.blank?, 'No hook requests received.'
        associate_requests(relevant_requests)

        assessments = gather_assessments
        unobserved = select_unobserved(assessments)
        check_declared_types(unobserved)
        log_info_messages(assessments)
        check_missing_types(unobserved)
        pass pass_message if unobserved.blank?

        identifier = SecureRandom.hex(32)
        attest_true_url = resume_pass_url_for(identifier)
        attest_false_url = resume_fail_url_for(
          identifier, message: 'Not all must support elements demonstrated. See messages for details.'
        )
        output(attest_true_url:)
        output(attest_false_url:)

        wait(identifier:, message: attestation_message(unobserved, attest_true_url, attest_false_url))
      end
    end
  end
end
