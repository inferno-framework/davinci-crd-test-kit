require_relative '../../../../../lib/davinci_crd_test_kit/client/v2.2.1/client_cross_hook_group'
require_relative '../../../../../lib/davinci_crd_test_kit/generator/must_support_test_generator'
require_relative 'complete_resources'

RSpec.describe DaVinciCRDTestKit::V221::RequestMustSupportWithAttestationOption, :request do
  let(:suite_id) { 'crd_client_v221' }
  let(:test_session) { repo_create(:test_session, test_suite_id: suite_id) }
  let(:results_repo) { Inferno::Repositories::Results.new }
  let(:ig_version) { 'v2.2.1' }

  let(:base_url) { "#{Inferno::Application['base_url']}/custom/crd_client_v221" }
  let(:known_token) { 'abc123' }
  let(:attest_true_url) { "#{base_url}/resume_pass?token=#{known_token}" }
  let(:decline_message) do
    ERB::Util.url_encode('Not all must support elements demonstrated. See messages for details.')
  end
  let(:attest_false_url) { "#{base_url}/resume_fail?token=#{known_token}&message=#{decline_message}" }
  let(:receiving_result) { repo_create(:result, test_session_id: test_session.id) }
  let(:complete_service_request) { DaVinciCRDTestKit::CompleteResources::SERVICE_REQUEST }
  let(:service_request_test) { test_for([{ resource_type: 'ServiceRequest', profile_keys: ['service_request'] }]) }

  before { allow(SecureRandom).to receive(:hex).and_return(known_token) }

  def hook_request_body(context: {}, prefetch: {})
    { hook: 'order-sign', hookInstance: SecureRandom.uuid, context:, prefetch: }.to_json
  end

  def draft_orders(*resources)
    { draftOrders: { resourceType: 'Bundle', entry: resources.map { |one| { resource: one } } } }
  end

  def create_request(body)
    repo_create(:request, test_session_id: test_session.id, request_body: body, result: receiving_result,
                          tags: [DaVinciCRDTestKit::CROSS_HOOK_ANALYSIS_TAG])
  end

  def test_for(profiles)
    Class.new(described_class) do
      config(options: { ig_version: 'v2.2.1', profiles: })
    end
  end

  # The result returned by `run` does not carry its requests, so they are read back from the database.
  def attached_request_ids(result)
    Inferno::Repositories::Results::Model.find(id: result.id).requests.map(&:id)
  end

  def all_types_selected(inputs = {})
    generator = DaVinciCRDTestKit::Generator::MustSupportTestGenerator
    {
      order_types_supported: DaVinciCRDTestKit::ProfilesAndResourceTypes::ORDER_RESOURCE_TYPES.to_json,
      supporting_types_supported: generator::SUPPORTING_TYPE_OPTIONS.to_json
    }.merge(inputs)
  end

  describe 'when no requests have been received' do
    it 'skips' do
      result = run(service_request_test, all_types_selected)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('No hook requests received')
    end
  end

  describe 'when every must support element is observed' do
    before { create_request(hook_request_body(context: draft_orders(complete_service_request))) }

    it 'passes without waiting for an attestation' do
      result = run(service_request_test, all_types_selected)

      expect(result.result).to eq('pass')
      expect(result.result_message).to include('All must support elements were observed')
    end

    it 'records messages for the instances examined and the observed elements' do
      result = run(service_request_test, all_types_selected)
      messages = results_repo.current_results_for_test_session_and_runnables(
        test_session.id, [service_request_test]
      ).first.messages
      counts, observed = messages.map(&:message)

      expect(messages.map(&:type)).to eq(['info', 'info'])
      expect(counts).to eq('Observed 1 ServiceRequest instance(s) across 1 hook request(s).')
      expect(observed).to start_with('Observed must support elements for CRD Service Request: ')
      expect(observed).to include('`reasonReference`')
      expect(result.result).to eq('pass')
    end
  end

  describe 'when some must support elements are unobserved' do
    let(:partial_service_request) { complete_service_request.except(:reasonReference, :locationReference) }

    before { create_request(hook_request_body(context: draft_orders(partial_service_request))) }

    it 'waits for an attestation naming the missing elements' do
      result = run(service_request_test, all_types_selected)

      expect(result.result).to eq('wait')
      expect(result.result_message).to include('reasonReference')
      expect(result.result_message).to include('locationReference')
      expect(result.result_message).to include('does not capture')
    end

    it 'links the profile page in the attestation' do
      result = run(service_request_test, all_types_selected)

      expect(result.result_message).to include(
        '(http://hl7.org/fhir/us/davinci-crd/2.2.1/en/StructureDefinition-profile-servicerequest.html)'
      )
    end

    it 'reports the number of instances it looked at' do
      result = run(service_request_test, all_types_selected)

      expect(result.result_message).to include('observed 1 `ServiceRequest` instance')
    end

    it 'logs messages for the instances examined and the observed and unobserved elements' do
      run(service_request_test, all_types_selected)
      messages = results_repo.current_results_for_test_session_and_runnables(
        test_session.id, [service_request_test]
      ).first.messages.map(&:message)
      counts, observed, unobserved = messages

      expect(messages.length).to eq(3)
      expect(counts).to eq('Observed 1 ServiceRequest instance(s) across 1 hook request(s).')
      expect(observed).to start_with('Observed must support elements for CRD Service Request: ')
      expect(observed).to_not include('`reasonReference`')
      expect(unobserved).to start_with(
        'Unobserved must support elements covered by the attestation for CRD Service Request: '
      )
      expect(unobserved).to include('`reasonReference`')
      expect(unobserved).to include('`locationReference`')
    end

    it 'attaches the requests it examined while waiting for an attestation' do
      result = run(service_request_test, all_types_selected)

      expect(result.result).to eq('wait')
      expect(attached_request_ids(result).length).to eq(1)
    end

    it 'offers both attestation links as outputs' do
      result = run(service_request_test, all_types_selected)
      outputs = result.outputs.to_h { |output| [output['name'], output['value']] }

      expect(outputs['attest_true_url']).to eq(attest_true_url)
      expect(outputs['attest_false_url']).to eq(attest_false_url)
    end

    it 'passes when the tester follows the attestation link' do
      result = run(service_request_test, all_types_selected)
      expect(result.result).to eq('wait')

      get(attest_true_url)

      expect(results_repo.find(result.id).result).to eq('pass')
    end

    it 'fails with a result message when the tester declines the attestation' do
      result = run(service_request_test, all_types_selected)
      expect(result.result).to eq('wait')

      get(attest_false_url)

      declined = results_repo.find(result.id)
      expect(declined.result).to eq('fail')
      expect(declined.result_message).to eq('Not all must support elements demonstrated. See messages for details.')
    end
  end

  describe 'when no must support elements are observed' do
    before { create_request(hook_request_body(context: draft_orders({ resourceType: 'ServiceRequest', id: 'sr1' }))) }

    it 'says so in place of the observed elements message' do
      run(service_request_test, all_types_selected)
      messages = results_repo.current_results_for_test_session_and_runnables(
        test_session.id, [service_request_test]
      ).first.messages.map(&:message)
      counts, observed, unobserved = messages

      expect(messages.length).to eq(3)
      expect(counts).to eq('Observed 1 ServiceRequest instance(s) across 1 hook request(s).')
      expect(observed).to eq('No must support elements observed for CRD Service Request.')
      expect(unobserved).to start_with(
        'Unobserved must support elements covered by the attestation for CRD Service Request: '
      )
    end
  end

  describe 'when the resource type is not present at all' do
    before { create_request(hook_request_body(context: draft_orders(complete_service_request))) }

    it 'skips when the tester selected the type as supported' do
      profiles = [{ resource_type: 'VisionPrescription', profile_keys: ['vision_prescription'] }]

      result = run(test_for(profiles), all_types_selected)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('`VisionPrescription` resource type, but no instances')
    end

    it 'skips when the type is required of every CRD client' do
      result = run(test_for([{ resource_type: 'Coverage', profile_keys: ['coverage'] }]), all_types_selected)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('CRD clients are required to support the `Coverage` resource type')
    end

    it 'passes when the tester did not select the type as supported' do
      profiles = [{ resource_type: 'VisionPrescription', profile_keys: ['vision_prescription'] }]

      result = run(test_for(profiles), all_types_selected(order_types_supported: ['ServiceRequest'].to_json))

      expect(result.result).to eq('pass')
      expect(result.result_message).to include('No instances of VisionPrescription observed')
    end
  end

  describe 'resource location within the request' do
    it 'finds resources carried only in prefetch' do
      create_request(hook_request_body(prefetch: { orders: complete_service_request }))

      expect(run(service_request_test, all_types_selected).result).to eq('pass')
    end

    it 'finds resources carried only in context' do
      create_request(hook_request_body(context: draft_orders(complete_service_request)))

      expect(run(service_request_test, all_types_selected).result).to eq('pass')
    end

    it 'pools instances across several requests so coverage can accumulate' do
      create_request(hook_request_body(context: draft_orders(complete_service_request.except(:reasonReference))))
      create_request(hook_request_body(context: draft_orders(complete_service_request.except(:performer))))

      expect(run(service_request_test, all_types_selected).result).to eq('pass')
    end
  end

  describe 'a test covering several profiles at once' do
    before { create_request(hook_request_body(context: draft_orders(complete_service_request))) }

    it 'skips on the absent type rather than attesting for it' do
      result = run(test_for([
                              { resource_type: 'ServiceRequest', profile_keys: ['service_request'] },
                              { resource_type: 'Location', profile_keys: ['location'] }
                            ]), all_types_selected)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('supports the `Location` resource type, but no instances were observed')
    end

    it 'names every absent type in the skip message' do
      result = run(test_for([
                              { resource_type: 'Location', profile_keys: ['location'] },
                              { resource_type: 'Organization', profile_keys: ['organization'] }
                            ]), all_types_selected)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('supports the `Location` resource type')
      expect(result.result_message).to include('supports the `Organization` resource type')
    end

    it 'fails on a contradicted type rather than skipping for an absent one' do
      result = run(test_for([
                              { resource_type: 'ServiceRequest', profile_keys: ['service_request'] },
                              { resource_type: 'Location', profile_keys: ['location'] }
                            ]), all_types_selected(order_types_supported: [].to_json))

      expect(result.result).to eq('fail')
      expect(result.result_message).to include('Observed 1 `ServiceRequest` instance')
    end
  end

  # Kept apart from the group above, whose complete ServiceRequest would leave no element unobserved.
  describe 'a test covering several profiles where an observed type has unobserved elements' do
    let(:test) do
      test_for([
                 { resource_type: 'ServiceRequest', profile_keys: ['service_request'] },
                 { resource_type: 'Location', profile_keys: ['location'] }
               ])
    end

    before do
      create_request(hook_request_body(context: draft_orders(complete_service_request.except(:reasonReference))))
    end

    it 'skips on the absent type rather than attesting for the observed one, after logging its unobserved elements' do
      result = run(test, all_types_selected)
      messages = results_repo.current_results_for_test_session_and_runnables(test_session.id, [test]).first.messages
      unobserved = messages.map(&:message).find { |message| message.start_with?('Unobserved must support elements') }

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('supports the `Location` resource type, but no instances were observed')
      expect(unobserved).to start_with(
        'Unobserved must support elements covered by the attestation for CRD Service Request: '
      )
      expect(unobserved).to include('`reasonReference`')
    end
  end

  describe 'Appointment, which is checked against both profiles at once' do
    let(:appointment_test) do
      test_for([{ resource_type: 'Appointment', title: 'CRD Appointment',
                  profile_keys: %w[appointment_with_order appointment_without_order] }])
    end

    it 'reports elements required only by the with-order profile as unobserved' do
      appointment = { resourceType: 'Appointment', id: 'a1', status: 'booked',
                      participant: [{ status: 'accepted' }] }
      create_request(hook_request_body(context: { appointments: { resourceType: 'Bundle',
                                                                  entry: [{ resource: appointment }] } }))

      result = run(appointment_test, all_types_selected)

      expect(result.result).to eq('wait')
      expect(result.result_message).to include('basedOn')
    end
  end

  # NutritionOrder's schedule elements are must support choices: each may be populated on the oralDiet,
  # supplement, or enteralFormula schedule.
  describe 'NutritionOrder, whose schedule elements are must support choices' do
    let(:nutrition_order_test) do
      test_for([{ resource_type: 'NutritionOrder', profile_keys: ['nutrition_order'] }])
    end

    # The supplement and enteralFormula schedules set only repeat.frequency, period, and periodUnit.
    let(:nutrition_order_without_oral_diet_schedule) do
      nutrition_order = DaVinciCRDTestKit::CompleteResources::NUTRITION_ORDER
      nutrition_order.merge(oralDiet: nutrition_order[:oralDiet].except(:schedule))
    end

    def logged_messages
      results_repo.current_results_for_test_session_and_runnables(
        test_session.id, [nutrition_order_test]
      ).first.messages.map(&:message)
    end

    before { create_request(hook_request_body(context: draft_orders(nutrition_order_without_oral_diet_schedule))) }

    it 'lists a choice met on another location once rather than its individual locations' do
      run(nutrition_order_test, all_types_selected)
      observed = logged_messages[1]

      %w[repeat repeat.frequency repeat.period repeat.periodUnit].each do |element|
        expect(observed).to include("`#{element}` (on one of its locations)")
      end
      expect(observed).to_not include('`supplement.schedule.repeat.frequency`')
      expect(observed).to_not include('`oralDiet.schedule.repeat.frequency`')
    end

    it 'does not list a choice that no location met as observed' do
      run(nutrition_order_test, all_types_selected)
      _counts, observed, unobserved = logged_messages

      %w[event repeat.count repeat.bounds[x]:boundsPeriod].each do |element|
        expect(observed).to_not include("`#{element}` (on one of its locations)")
      end
      expect(unobserved).to include('`oralDiet.schedule.event`')
      expect(unobserved).to include('`supplement.schedule.repeat.count`')
      expect(unobserved).to include('`enteralFormula.administration.schedule.repeat.bounds[x]:boundsPeriod`')
      expect(unobserved).to_not include('repeat.frequency')
    end
  end

  describe 'request association' do
    let(:location_test) { test_for([{ resource_type: 'Location', profile_keys: ['location'] }]) }
    let!(:service_request_request) do
      create_request(hook_request_body(context: draft_orders(complete_service_request)))
    end
    let!(:location_request) do
      create_request(hook_request_body(prefetch: { location: DaVinciCRDTestKit::CompleteResources::LOCATION }))
    end

    it 'attaches only the hook requests carrying the resource type under test' do
      service_request_result = run(service_request_test, all_types_selected)

      expect(attached_request_ids(service_request_result)).to eq([service_request_request.id])
    end

    it 'attaches each test its own requests when the extraction is shared' do
      scratch = {}
      service_request_result = run(service_request_test, all_types_selected, scratch)
      location_result = run(location_test, all_types_selected, scratch)

      expect(attached_request_ids(service_request_result)).to eq([service_request_request.id])
      expect(attached_request_ids(location_result)).to eq([location_request.id])
    end

    it 'attaches every considered hook request when none carried the resource type' do
      vision_prescription_test = test_for([{ resource_type: 'VisionPrescription',
                                             profile_keys: ['vision_prescription'] }])

      vision_prescription_result = run(vision_prescription_test, all_types_selected)

      expect(attached_request_ids(vision_prescription_result))
        .to contain_exactly(service_request_request.id, location_request.id)
    end
  end

  describe 'every resource type the group checks' do
    let(:complete_resources) do
      resources = DaVinciCRDTestKit::CompleteResources
      {
        'ServiceRequest' => [resources::SERVICE_REQUEST],
        'VisionPrescription' => [resources::VISION_PRESCRIPTION],
        'NutritionOrder' => [resources::NUTRITION_ORDER],
        'MedicationRequest' => resources::MEDICATION_REQUESTS,
        'DeviceRequest' => resources::DEVICE_REQUESTS,
        'CommunicationRequest' => [resources::COMMUNICATION_REQUEST],
        'Encounter' => [resources::ENCOUNTER],
        'Coverage' => [resources::COVERAGE],
        'Device' => [resources::DEVICE],
        'Medication' => [resources::MEDICATION],
        'Location' => [resources::LOCATION],
        'Organization' => [resources::ORGANIZATION],
        'Patient' => [resources::PATIENT],
        'Practitioner' => [resources::PRACTITIONER],
        'PractitionerRole' => [resources::PRACTITIONER_ROLE],
        'Appointment' => [resources::APPOINTMENT]
      }
    end

    DaVinciCRDTestKit::Generator::MustSupportTestGenerator::TEST_DEFINITIONS.each do |definition|
      it "passes when every #{definition[:profiles].first[:resource_type]} must support element is observed" do
        resource_type = definition[:profiles].first[:resource_type]
        complete_resources.fetch(resource_type).each do |resource|
          create_request(hook_request_body(prefetch: { resource: }))
        end

        result = run(test_for(definition[:profiles]), all_types_selected)

        expect(result.result).to eq('pass'), "#{resource_type}: #{result.result_message}"
      end
    end
  end

  # Attestations are only worth a tester's time where the resource type was actually expected.
  describe 'resource types that were not expected' do
    let(:appointment_test) do
      test_for([{ resource_type: 'Appointment', title: 'CRD Appointment', supporting_profile: true,
                  profile_keys: %w[appointment_with_order appointment_without_order] }])
    end
    let(:location_test) { test_for([{ resource_type: 'Location', profile_keys: ['location'] }]) }

    def hook_request(hook_tag)
      repo_create(:request, test_session_id: test_session.id, result: receiving_result,
                            request_body: hook_request_body(prefetch: { patient: { resourceType: 'Patient' } }),
                            tags: [DaVinciCRDTestKit::CROSS_HOOK_ANALYSIS_TAG, hook_tag])
    end

    # Encounter.appointment is must support, so an Appointment can be expected without the
    # appointment-book hook ever being invoked.
    it 'skips when Appointment is selected but not observed, even though appointment-book was never invoked' do
      hook_request(DaVinciCRDTestKit::ORDER_SIGN_TAG)

      result = run(appointment_test, all_types_selected)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('The tester indicated the CRD client supports the `Appointment`')
    end

    it 'passes without an attestation when Appointment was deselected and appointment-book never invoked' do
      hook_request(DaVinciCRDTestKit::ORDER_SIGN_TAG)

      result = run(appointment_test,
                   all_types_selected(supporting_types_supported: %w[Encounter Practitioner].to_json))

      expect(result.result).to eq('pass')
      expect(result.result_message).to include('No instances of Appointment observed')
    end

    it 'fails when Appointment was deselected but appointment-book was invoked' do
      hook_request(DaVinciCRDTestKit::APPOINTMENT_BOOK_TAG)

      result = run(appointment_test,
                   all_types_selected(supporting_types_supported: %w[Encounter Practitioner].to_json))

      expect(result.result).to eq('fail')
      expect(result.result_message).to include('invoked the `appointment-book` hook(s)')
    end

    it 'passes without an attestation when the tester did not select the type' do
      create_request(hook_request_body(context: draft_orders(complete_service_request)))

      result = run(location_test,
                   all_types_selected(supporting_types_supported: %w[Organization Practitioner].to_json))

      expect(result.result).to eq('pass')
      expect(result.result_message).to include('No instances of Location observed')
      expect(result.result_message).to include('does not support this resource type')
    end

    it 'fails when a type the tester did not select was observed anyway' do
      create_request(hook_request_body(prefetch: { resource: DaVinciCRDTestKit::CompleteResources::LOCATION }))

      result = run(location_test,
                   all_types_selected(supporting_types_supported: %w[Organization Practitioner].to_json))

      expect(result.result).to eq('fail')
      expect(result.result_message).to include('Observed 1 `Location` instance')
      expect(result.result_message).to include('does not support this resource type')
    end

    # A client need not support any of these types, so clearing the input expects none of them.
    it 'expects no types when the tester cleared the input' do
      create_request(hook_request_body(context: draft_orders(complete_service_request)))

      result = run(location_test, all_types_selected(supporting_types_supported: [].to_json))

      expect(result.result).to eq('pass')
      expect(result.result_message).to include('No instances of Location observed')
    end
  end

  # When a type is both selectable and gated on hooks, selecting it makes it expected, and invoking
  # one of its hooks while it is deselected contradicts the tester's declaration.
  describe 'a type governed by both an input and requiring hooks' do
    let(:encounter_test) { test_for([{ resource_type: 'Encounter', profile_keys: ['encounter'] }]) }
    let(:encounter) { { resourceType: 'Encounter', id: 'e1', status: 'in-progress' } }

    def hook_request(hook_tag, prefetch: { patient: { resourceType: 'Patient' } })
      repo_create(:request, test_session_id: test_session.id, result: receiving_result,
                            request_body: hook_request_body(prefetch:),
                            tags: [DaVinciCRDTestKit::CROSS_HOOK_ANALYSIS_TAG, hook_tag])
    end

    it 'skips when the type is selected but not observed, even though no requiring hook was invoked' do
      hook_request(DaVinciCRDTestKit::ORDER_SIGN_TAG)

      result = run(encounter_test, supporting_types_supported: ['Encounter'].to_json)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('The tester indicated the CRD client supports the `Encounter`')
    end

    it 'fails when a requiring hook was invoked but the type was not selected' do
      hook_request(DaVinciCRDTestKit::ENCOUNTER_START_TAG)

      result = run(encounter_test, supporting_types_supported: [].to_json)

      expect(result.result).to eq('fail')
      expect(result.result_message).to include('invoked the `encounter-start` hook(s)')
      expect(result.result_message).to include('does not support this resource type')
    end

    it 'skips when the type is selected and a requiring hook was invoked but it was not observed' do
      hook_request(DaVinciCRDTestKit::ENCOUNTER_START_TAG)

      result = run(encounter_test, supporting_types_supported: ['Encounter'].to_json)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('The tester indicated the CRD client supports the `Encounter`')
    end

    it 'passes vacuously when neither selected nor required by an invoked hook' do
      hook_request(DaVinciCRDTestKit::ORDER_SIGN_TAG)

      result = run(encounter_test, supporting_types_supported: [].to_json)

      expect(result.result).to eq('pass')
      expect(result.result_message).to include('does not support this resource type')
    end

    it 'fails when an unselected type is observed alongside an invoked requiring hook' do
      hook_request(DaVinciCRDTestKit::ENCOUNTER_START_TAG, prefetch: { encounter: })

      result = run(encounter_test, supporting_types_supported: [].to_json)

      expect(result.result).to eq('fail')
      expect(result.result_message).to include('invoked the `encounter-start` hook(s)')
    end

    it 'fails when an unselected type is observed and no requiring hook was invoked' do
      hook_request(DaVinciCRDTestKit::ORDER_SIGN_TAG, prefetch: { encounter: })

      result = run(encounter_test, supporting_types_supported: [].to_json)

      expect(result.result).to eq('fail')
      expect(result.result_message).to include('Observed 1 `Encounter` instance')
    end
  end

  # Every test in the group analyzes the same pooled requests, so the extraction is done once and
  # shared through scratch rather than repeated by each test instance.
  describe 'extraction reuse across tests' do
    let(:scratch) { {} }
    let(:location_test) { test_for([{ resource_type: 'Location', profile_keys: ['location'] }]) }

    before { create_request(hook_request_body(context: draft_orders(complete_service_request))) }

    it 'parses the requests once for several tests' do
      run(service_request_test, {}, scratch)
      extraction = scratch[:must_support_extraction]

      run(location_test, {}, scratch)

      expect(scratch[:must_support_extraction]).to be(extraction)
    end

    it 'reaches the same verdicts whether or not the extraction is shared' do
      expect(run(service_request_test, all_types_selected, scratch).result).to eq('pass')
      expect(run(service_request_test, all_types_selected, {}).result).to eq('pass')
    end

    it 're-extracts once further hook requests arrive' do
      expect(run(service_request_test, all_types_selected, scratch).result).to eq('pass')

      create_request(hook_request_body(prefetch: { resource: DaVinciCRDTestKit::CompleteResources::LOCATION }))

      expect(run(location_test, all_types_selected, scratch).result).to eq('pass')
    end
  end
end
