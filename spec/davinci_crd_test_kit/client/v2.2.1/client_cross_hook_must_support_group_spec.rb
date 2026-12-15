require_relative '../../../../lib/davinci_crd_test_kit/client/v2.2.1/client_cross_hook_group'
require_relative '../../../../lib/davinci_crd_test_kit/generator/must_support_test_generator'

RSpec.describe DaVinciCRDTestKit::V221::ClientCrossHookMustSupportGroup do
  let(:suite_id) { 'crd_client_v221' }
  let(:group) { described_class }
  let(:generator) { DaVinciCRDTestKit::Generator::MustSupportTestGenerator }
  let(:definitions) { generator::TEST_DEFINITIONS }
  let(:ig_version) { generator::IG_VERSION }
  let(:conf3) { generator::CONF_3 }
  let(:hook3) { generator::HOOK_3 }

  let(:requests_group) { group.groups.find { |child| child.id.to_s.end_with?(generator::REQUESTS_GROUP_ID) } }
  let(:responses_group) { group.groups.find { |child| child.id.to_s.end_with?(generator::RESPONSES_GROUP_ID) } }
  let(:all_tests) { group.groups.flat_map(&:tests) }

  # The generated must support tests, excluding the order signing test.
  let(:must_support_tests) do
    requests_group.tests.select { |test| test.id.to_s.end_with?(*definition_ids) }
  end

  let(:definition_ids) { definitions.map { |definition| definition[:id].to_s } }

  let(:reference_tests) do
    requests_group.tests.select { |test| test.id.to_s.end_with?('_reference_resolution') }
  end

  it 'places each reference test directly after the element test for the same resource type' do
    ids = requests_group.tests.map { |test| test.id.to_s.split('-').last }

    reference_tests.each do |test|
      id = test.id.to_s.split('-').last
      expect(ids[ids.index(id) - 1]).to eq(id.delete_suffix('_reference_resolution'))
    end
  end

  it 'locks the order types input, so it is changed by re-running registration' do
    input = group.config.input(:order_types_supported)
    expect(input.locked).to be(true)
    expect(input.description).to include(DaVinciCRDTestKit::ClientInputHelper.set_by_registration_note)
    expect(input.description).to_not include('unchecking')
  end

  it 'splits its tests into a Requests and a Responses group' do
    expect(group.tests).to be_empty
    expect(group.groups.map(&:title)).to eq(%w[Requests Responses])
  end

  it 'holds one test per resource type, a reference test per type with must support references, ' \
     'and the order signing test in the Requests group' do
    expect(definitions.length).to eq(16)
    expect(reference_tests.length).to eq(12)
    expect(requests_group.tests.length).to eq(29)
    expect(requests_group.tests.last.id.to_s).to end_with(generator::ORDER_TYPES_SIGNED_TEST_ID)
  end

  it 'holds the coverage information test in the Responses group' do
    expect(responses_group.tests.map { |test| test.id.to_s.split('-').last })
      .to eq([generator::COVERAGE_INFORMATION_TEST_ID])
  end

  # Each test issues its own attestation, so a tester answers for one resource type at a time
  it 'checks exactly one resource type per test' do
    definitions.each do |definition|
      expect(definition[:profiles].length).to eq(1), "#{definition[:id]} batches multiple resource types"
    end
  end

  it 'gives every test a unique id and title' do
    expect(all_tests.map(&:id).uniq.length).to eq(all_tests.length)
    expect(all_tests.map(&:title).uniq.length).to eq(all_tests.length)
  end

  describe 'requirement coverage' do
    it 'verifies conf-3 on every must support test' do
      must_support_tests.each do |test|
        expect(test.verifies_requirements.map(&:to_s)).to include(conf3), "#{test.title} is missing conf-3"
      end
    end

    it 'verifies hook-3 only on the order request types' do
      with_hook3 = must_support_tests.select { |test| test.verifies_requirements.map(&:to_s).include?(hook3) }

      expect(with_hook3.map { |test| test.id.to_s.split('-').last }).to contain_exactly(
        'crd_v221_vision_prescription_must_support',
        'crd_v221_service_request_must_support',
        'crd_v221_nutrition_order_must_support',
        'crd_v221_medication_request_must_support',
        'crd_v221_device_request_must_support',
        'crd_v221_communication_request_must_support'
      )
    end
  end

  describe 'test configuration' do
    it 'points every profile key at generated metadata whose resource type matches' do
      definitions.each do |definition|
        definition[:profiles].each do |profile|
          profile[:profile_keys].each do |profile_key|
            metadata = DaVinciCRDTestKit::ProfileMetadata.for(ig_version, profile_key)

            expect(metadata.resource).to eq(profile[:resource_type]),
                                         "#{profile_key} constrains #{metadata.resource}, " \
                                         "but is configured under #{profile[:resource_type]}"
          end
        end
      end
    end

    it 'covers each request resource type exactly once across all tests' do
      resource_types = definitions.flat_map do |definition|
        definition[:profiles].map { |profile| profile[:resource_type] }
      end

      expect(resource_types).to eq(resource_types.uniq)
      expect(resource_types).to include('VisionPrescription', 'ServiceRequest', 'NutritionOrder',
                                        'MedicationRequest', 'DeviceRequest', 'CommunicationRequest',
                                        'Appointment', 'Encounter', 'Coverage', 'Location',
                                        'Organization', 'Patient', 'Practitioner', 'PractitionerRole')
    end

    it 'can find the resource type of every must support reference target profile' do
      definitions.flat_map { |definition| definition[:profiles] }.each do |profile|
        metadata = DaVinciCRDTestKit::ProfileMetadata.merged(ig_version, profile[:profile_keys])
        DaVinciCRDTestKit::MustSupportReferences.reference_elements(metadata).each do |element|
          (Array(element[:target_profiles]) + Array(element[:allowed_target_profiles])).each do |target_profile|
            next if DaVinciCRDTestKit::MustSupportReferences.base_resource_type(target_profile)

            expect(DaVinciCRDTestKit::ProfileMetadata.for_profile_url(ig_version, target_profile)&.resource)
              .to be_present, "no metadata for #{target_profile}, targeted by #{element[:path]}"
          end
        end
      end
    end

    it 'checks Appointment against both Appointment profiles' do
      appointment = definitions
        .find { |definition| definition[:id] == :crd_v221_appointment_must_support }

      expect(appointment[:profiles].first[:profile_keys])
        .to contain_exactly('appointment_with_order', 'appointment_without_order')
    end

    it 'gives each supporting profile its own test' do
      supporting_ids = [:crd_v221_coverage_must_support, :crd_v221_device_must_support,
                        :crd_v221_location_must_support, :crd_v221_medication_must_support,
                        :crd_v221_organization_must_support, :crd_v221_patient_must_support,
                        :crd_v221_practitioner_must_support, :crd_v221_practitioner_role_must_support]

      expect(definition_ids).to include(*supporting_ids.map(&:to_s))
    end

    # Whether a type is expected is decided by the inputs alone, so a type carried by particular
    # hooks has to be one the tester can deselect.
    it 'lets the tester deselect every type that particular hooks carry' do
      order_types = DaVinciCRDTestKit::ProfilesAndResourceTypes::ORDER_RESOURCE_TYPES
      selectable = order_types + generator::SUPPORTING_TYPE_OPTIONS

      expect(selectable).to include(*generator::REQUIRING_HOOKS.keys)
    end

    it 'flags every non request type as a supporting profile' do
      request_type_ids = ['crd_v221_vision_prescription_must_support', 'crd_v221_service_request_must_support',
                          'crd_v221_nutrition_order_must_support', 'crd_v221_medication_request_must_support',
                          'crd_v221_device_request_must_support', 'crd_v221_communication_request_must_support']

      definitions.each do |definition|
        expected = !request_type_ids.include?(definition[:id].to_s)
        flagged = definition[:profiles].all? { |profile| profile[:supporting_profile] == true }

        expect(flagged).to eq(expected), "#{definition[:id]} supporting_profile flag is #{flagged}"
      end
    end
  end

  describe 'descriptions' do
    it 'lists must support elements for every profile the test covers' do
      must_support_tests.each do |test|
        expect(test.description).to match(/^- `/), "#{test.title} lists no must support elements"
      end
    end

    it 'names the profile each supporting profile test covers' do
      {
        crd_v221_coverage_must_support: 'CRD Coverage',
        crd_v221_device_must_support: 'CRD Device',
        crd_v221_location_must_support: 'CRD Location',
        crd_v221_medication_must_support: 'CRD Medication',
        crd_v221_organization_must_support: 'CRD Organization',
        crd_v221_patient_must_support: 'CRD Patient',
        crd_v221_practitioner_must_support: 'CRD Practitioner',
        crd_v221_practitioner_role_must_support: 'HRex PractitionerRole Profile'
      }.each do |test_id, profile_name|
        test = requests_group.tests.find { |candidate| candidate.id.to_s.end_with?(test_id.to_s) }

        expect(test).to_not be_nil, "#{test_id} not found"
        expect(test.description).to include("### [#{profile_name}](")
      end
    end

    it 'points testers at the group where more requests can be demonstrated' do
      must_support_tests.each do |test|
        expect(test.description).to match(/Additional Hook\s+Invocations/)
      end
    end
  end
end
