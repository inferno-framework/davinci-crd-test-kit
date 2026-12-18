RSpec.describe DaVinciCRDTestKit::V221::CoverageInformationSystemActionValidationTest do
  let(:suite_id) { 'crd_server' }
  let(:runnable) { described_class }
  let(:results_repo) { Inferno::Repositories::Results.new }
  let(:request_result) { repo_create(:result, test_session_id: test_session.id) }
  let(:request_url) { 'http://example.com/cds-services/service' }
  let(:valid_coverage_info_system_action) do
    json = File.read(File.join(__dir__, '..', '..', '..', '..', 'fixtures', 'crd_authorization_hook_response.json'))
    JSON.parse(json)['systemActions'].first
  end
  let(:valid_response_body) do
    File.read(File.join(__dir__, '..', '..', '..', '..', 'fixtures', 'crd_authorization_hook_response.json'))
  end
  let(:cards) { JSON.parse(valid_response_body)['cards'] }
  let(:coverage_information_extension) do
    valid_coverage_info_system_action.dig('resource', 'extension', 0).deep_dup
  end
  let(:order_sign_request_body) do
    JSON.parse(File.read(File.join(__dir__, '..', '..', '..', '..', 'fixtures', 'order_sign_hook_request.json')))
  end
  let(:order_dispatch_request_body) do
    JSON.parse(File.read(File.join(__dir__, '..', '..', '..', '..', 'fixtures', 'order_dispatch_hook_request.json')))
  end
  let(:appointment_book_request_body) do
    JSON.parse(File.read(File.join(__dir__, '..', '..', '..', '..', 'fixtures', 'appointment_book_hook_request.json')))
  end
  let(:service_request_resource) do
    JSON.parse(File.read(File.join(__dir__, '..', '..', '..', '..', 'fixtures', 'crd_service_request_example.json')))
  end

  before do
    allow_any_instance_of(runnable).to receive(:resource_is_valid?).and_return(true)
  end

  def entity_result_message
    results_repo.current_results_for_test_session_and_runnables(test_session.id, [runnable])
      .first
      .messages
      .first
  end

  def create_hook_request(hook_name:, request_body:, actions:)
    repo_create(
      :request,
      result: request_result,
      direction: 'outgoing',
      url: request_url,
      request_body: request_body.to_json,
      response_body: { 'systemActions' => actions }.to_json,
      status: 200,
      tags: [hook_name]
    )
  end

  def stub_hook_requests(hook_name:, request_body:, actions:)
    allow_any_instance_of(runnable).to receive(:tested_hook_name).and_return(hook_name)
    create_hook_request(hook_name:, request_body:, actions:)
  end

  def coverage_info_action(resource)
    {
      'type' => 'update',
      'description' => "Added coverage information to #{resource['resourceType']} resource.",
      'resource' => resource
    }
  end

  def mock_bundle_with(*resources)
    {
      'resourceType' => 'Bundle',
      'type' => 'collection',
      'entry' => resources.map { |resource| { 'resource' => resource } }
    }
  end

  it 'passes when only the coverage-information extension changes for order-sign' do
    original_resource = order_sign_request_body.dig('context', 'draftOrders', 'entry', 0, 'resource')
    updated_resource = original_resource.deep_dup
    updated_resource['extension'] << coverage_information_extension.deep_dup
    action = coverage_info_action(updated_resource)
    stub_hook_requests(hook_name: 'order-sign', request_body: order_sign_request_body, actions: [action])

    allow_any_instance_of(runnable).to receive(:perform_response_logical_model_validation).and_return(nil)

    result = run(runnable, invoked_hook: 'order-sign')

    expect(result.result).to eq('pass'), result.result_message
  end

  it 'fails when a non-coverage-information field changes' do
    original_resource = order_sign_request_body.dig('context', 'draftOrders', 'entry', 0, 'resource')
    updated_resource = original_resource.deep_dup
    updated_resource['status'] = 'active'
    updated_resource['extension'] << coverage_information_extension.deep_dup
    action = coverage_info_action(updated_resource)
    stub_hook_requests(hook_name: 'order-sign', request_body: order_sign_request_body, actions: [action])

    allow_any_instance_of(runnable).to receive(:perform_response_logical_model_validation).and_return(nil)

    result = run(runnable, invoked_hook: 'order-sign')

    expect(result.result).to eq('fail')
    expect(entity_result_message.message).to include('changed outside the coverage-information extension')
  end

  it 'fails when a non-coverage-information extension changes' do
    original_resource = order_sign_request_body.dig('context', 'draftOrders', 'entry', 0, 'resource')
    updated_resource = original_resource.deep_dup
    updated_resource['extension'].first['valueString'] = 'updated-value'
    updated_resource['extension'] << coverage_information_extension.deep_dup
    action = coverage_info_action(updated_resource)
    stub_hook_requests(hook_name: 'order-sign', request_body: order_sign_request_body, actions: [action])

    allow_any_instance_of(runnable).to receive(:perform_response_logical_model_validation).and_return(nil)

    result = run(runnable, invoked_hook: 'order-sign')

    expect(result.result).to eq('fail')
    expect(entity_result_message.message).to include('changed outside the coverage-information extension')
  end

  it 'passes when resolving the original order-dispatch resource from the mock EHR bundle' do
    updated_resource = service_request_resource.deep_dup
    updated_resource['extension'] = [coverage_information_extension.deep_dup]
    action = coverage_info_action(updated_resource)
    stub_hook_requests(hook_name: 'order-dispatch', request_body: order_dispatch_request_body, actions: [action])

    allow_any_instance_of(runnable).to receive(:perform_response_logical_model_validation).and_return(nil)

    result = run(
      runnable,
      invoked_hook: 'order-sign',
      mock_ehr_bundle: mock_bundle_with(service_request_resource).to_json
    )

    expect(result.result).to eq('pass'), result.result_message
  end

  it 'passes when resolving the original order-dispatch resource from prefetch' do
    request_body = order_dispatch_request_body.deep_dup
    request_body['prefetch'] = { 'serviceRequest' => service_request_resource.deep_dup }
    updated_resource = service_request_resource.deep_dup
    updated_resource['extension'] = [coverage_information_extension.deep_dup]
    action = coverage_info_action(updated_resource)
    stub_hook_requests(hook_name: 'order-dispatch', request_body:, actions: [action])

    allow_any_instance_of(runnable).to receive(:perform_response_logical_model_validation).and_return(nil)

    result = run(runnable, invoked_hook: 'order-dispatch')

    expect(result.result).to eq('pass'), result.result_message
  end

  it 'passes when an appointment-book coverage update reorders participant keys and coding entries' do
    appointment_request = appointment_book_request_body.deep_dup
    original_resource = appointment_request.dig('context', 'appointments', 'entry', 0, 'resource')
    updated_resource = original_resource.deep_dup
    participants = updated_resource['participant']
    codings = updated_resource.dig('appointmentType', 'coding')

    # Confirm the fixture has enough entries and keys for the reordering checks to be meaningful.
    expect(participants.size).to be >= 2
    expect(participants.first.size).to be >= 2
    expect(codings.size).to be >= 2

    participants[0] = participants.first.to_a.reverse.to_h
    codings.reverse! # Order of arrays sometimes isn't meaningful, so check that we are not too strict
    updated_resource['extension'] = [coverage_information_extension.deep_dup]
    action = coverage_info_action(updated_resource)
    stub_hook_requests(hook_name: 'appointment-book', request_body: appointment_request, actions: [action])

    allow_any_instance_of(runnable).to receive(:perform_response_logical_model_validation).and_return(nil)

    result = run(runnable, invoked_hook: 'appointment-book')

    expect(result.result).to eq('pass'), result.result_message
  end

  it 'passes when appointment-book updates the basedOn ServiceRequest instead of the Appointment' do
    appointment_request = appointment_book_request_body.deep_dup
    appointment_request.dig('context', 'appointments', 'entry', 0, 'resource')['basedOn'] = [
      { 'reference' => 'ServiceRequest/example' }
    ]
    updated_resource = service_request_resource.deep_dup
    updated_resource['extension'] = [coverage_information_extension.deep_dup]
    action = coverage_info_action(updated_resource)
    stub_hook_requests(hook_name: 'appointment-book', request_body: appointment_request, actions: [action])

    allow_any_instance_of(runnable).to receive(:perform_response_logical_model_validation).and_return(nil)

    result = run(
      runnable,
      invoked_hook: 'appointment-book',
      mock_ehr_bundle: mock_bundle_with(service_request_resource).to_json
    )

    expect(result.result).to eq('pass'), result.result_message
  end

  it 'warns when it cannot resolve the original source resource for comparison' do
    updated_resource = service_request_resource.deep_dup
    updated_resource['extension'] = [coverage_information_extension.deep_dup]
    action = coverage_info_action(updated_resource)
    stub_hook_requests(hook_name: 'order-dispatch', request_body: order_dispatch_request_body, actions: [action])

    allow_any_instance_of(runnable).to receive(:perform_response_logical_model_validation).and_return(nil)

    result = run(runnable, invoked_hook: 'order-dispatch')

    expect(result.result).to eq('pass'), result.result_message
    expect(entity_result_message.type).to eq('warning')
    expect(entity_result_message.message).to match(/could not resolve the original source resource/i)
  end

  it 'skips if no successful hook responses were received' do
    repo_create(
      :request,
      direction: 'outgoing',
      test_session_id: test_session.id,
      result: request_result,
      request_body: nil,
      response_body: nil,
      tags: [DaVinciCRDTestKit::ORDER_SIGN_TAG],
      status: 400
    )

    allow_any_instance_of(runnable).to receive(:tested_hook_name).and_return('order-sign')

    result = run(runnable, invoked_hook: 'order-sign')

    expect(result.result).to eq('skip'), result.result_message
    expect(result.result_message).to include('No successful hook responses')
  end

  it 'skips if no Coverage Information actions present' do
    repo_create(
      :request,
      direction: 'outgoing',
      test_session_id: test_session.id,
      result: request_result,
      request_body: nil,
      response_body: { cards: [cards.last] }.to_json,
      tags: [DaVinciCRDTestKit::ORDER_SIGN_TAG],
      status: 200
    )

    allow_any_instance_of(runnable).to receive(:tested_hook_name).and_return('order-sign')

    result = run(runnable, invoked_hook: 'order-sign')

    expect(result.result).to eq('skip'), result.result_message
    expect(result.result_message).to include('do not contain any Coverage Information system actions')
  end

  it 'fails if the Coverage Information action is not valid' do
    repo_create(
      :request,
      direction: 'outgoing',
      test_session_id: test_session.id,
      result: request_result,
      request_body: nil,
      response_body: valid_response_body,
      tags: [DaVinciCRDTestKit::ORDER_SIGN_TAG],
      status: 200
    )

    allow_any_instance_of(runnable).to receive(:tested_hook_name).and_return('order-sign')
    allow_any_instance_of(runnable).to receive(:conforms_to_logical_model?).and_return(nil)
    allow_any_instance_of(runnable).to(
      receive(:manually_check_action_specific_errors)
        .and_return(
          [
            OpenStruct.new(severity: 'error', message: 'ERROR MESSAGE')
          ]
        )
    )
    result = run(runnable, invoked_hook: 'order-sign')
    expect(result.result).to eq('fail'), result.result_message
    expect(result.result_message).to include('Not all Coverage Information')
    expect(entity_result_message.message).to include('ERROR MESSAGE')
  end
end
