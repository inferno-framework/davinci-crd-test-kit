require_relative '../../../../../lib/davinci_crd_test_kit/client/v2.2.1/verify_request/hook_request_granted_scopes_test'

RSpec.describe DaVinciCRDTestKit::V221::HookRequestGrantedScopesTest do
  let(:suite_id) { 'crd_client_v221' }
  let(:results_repo) { Inferno::Repositories::Results.new }
  let(:result) { repo_create(:result, test_session_id: test_session.id) }

  let(:test) do
    Class.new(described_class) do
      config(options: { hook_name: 'appointment-book', crd_interaction_group: 'appointment-book' })
    end
  end

  let(:us_core_3_resources) { DaVinciCRDTestKit::CRDClientOptions::US_CORE_3_RESOURCE_TYPES }
  let(:us_core_6_7_resources) { DaVinciCRDTestKit::CRDClientOptions::US_CORE_6_7_RESOURCE_TYPES }

  def resource_scopes(resources, level: 'user', interaction: 'rs')
    resources.map { |r| "#{level}/#{r}.#{interaction}" }.join(' ')
  end

  def create_hook_request(scope:, tags: ['appointment-book'])
    body = {
      'hookInstance' => 'd1577c69-dfbe-44ad-ba6d-3e05e953b2ea',
      'hook' => 'appointment-book',
      'fhirAuthorization' => {
        'access_token' => 'SAMPLE_TOKEN',
        'token_type' => 'Bearer',
        'expires_in' => 300,
        'scope' => scope,
        'subject' => 'cds-service'
      }
    }
    create_raw_hook_request(body.to_json, tags:)
  end

  def create_raw_hook_request(request_body, tags: ['appointment-book'])
    repo_create(
      :request,
      direction: 'incoming',
      url: 'https://example.com/cds-services/appointment-book-service',
      result:,
      test_session_id: test_session.id,
      request_body:,
      status: 200,
      tags:
    )
  end

  def result_messages
    results_repo.current_results_for_test_session_and_runnables(test_session.id, [test])
      .first
      .messages
  end

  def us_core_session(version)
    repo_create(:test_session, test_suite_id: suite_id, suite_options: [
                  Inferno::DSL::SuiteOption.new(id: :us_core_version, value: version)
                ])
  end

  it 'declares the order types input as locked, so it is set by re-running registration' do
    expect(described_class.config.input(:order_types_supported).locked).to be(true)
  end

  it 'offers every order type in the order types input and selects them all by default' do
    input = described_class.config.input(:order_types_supported)
    order_types = DaVinciCRDTestKit::ProfilesAndResourceTypes::ORDER_RESOURCE_TYPES
    expect(input.default).to eq(order_types)
    expect(input.options[:list_options].map { |option| option[:value] }).to eq(order_types)
  end

  it 'skips when no hook requests have been received' do
    result = run(test)
    expect(result.result).to eq('skip')
    expect(result.result_message).to include('No appointment-book hook requests received')
  end

  context 'with US Core 3 selected' do
    let(:test_session) { us_core_session(DaVinciCRDTestKit::CRDClientOptions::US_CORE_3) }

    it 'passes with valid user-level resource scopes' do
      create_hook_request(scope: resource_scopes(us_core_3_resources, level: 'user'))
      result = run(test)
      expect(result.result).to eq('pass')
    end

    it 'passes with valid patient-level resource scopes' do
      create_hook_request(scope: resource_scopes(us_core_3_resources, level: 'patient'))
      result = run(test)
      expect(result.result).to eq('pass')
    end

    it 'passes with multiple valid requests' do
      create_hook_request(scope: resource_scopes(us_core_3_resources, level: 'user'))
      create_hook_request(scope: resource_scopes(us_core_3_resources, level: 'patient'))
      result = run(test)
      expect(result.result).to eq('pass')
    end

    it 'fails when granted scopes are missing required resource types' do
      partial_resources = us_core_3_resources - ['Patient', 'Condition']
      create_hook_request(scope: resource_scopes(partial_resources))
      result = run(test)
      expect(result.result).to eq('fail')
      messages = result_messages.map(&:message)
      missing_message = messages.find { |m| m.include?('missing the following requested resource types') }
      expect(missing_message).to be_present
      expect(missing_message).to include('Patient')
      expect(missing_message).to include('Condition')
    end

    it 'fails when granted scopes include resource types that were not requested' do
      extra_resources = us_core_3_resources + ['Claim', 'Specimen']
      create_hook_request(scope: resource_scopes(extra_resources))
      result = run(test)
      expect(result.result).to eq('fail')
      messages = result_messages.map(&:message)
      extra_message = messages.find { |m| m.include?('beyond what was requested') }
      expect(extra_message).to be_present
      expect(extra_message).to include('Claim')
      expect(extra_message).to include('Specimen')
    end

    it 'passes when Coverage, which is not a US Core 3.1.1 type, is also granted' do
      create_hook_request(scope: resource_scopes(us_core_3_resources + ['Coverage']))
      result = run(test)
      expect(result.result).to eq('pass')
    end

    it 'passes when ServiceRequest, which is not a US Core 3.1.1 type, is also granted' do
      create_hook_request(scope: resource_scopes(us_core_3_resources + ['ServiceRequest']))
      result = run(test)
      expect(result.result).to eq('pass')
    end

    describe 'with malformed hook requests' do
      it 'fails when the request body is not a JSON object' do
        create_raw_hook_request('[1]')
        result = run(test)
        expect(result.result).to eq('fail')
        expect(result_messages.map(&:message)).to include('(Request 1) Request body is not a JSON object.')
      end

      it 'fails when the request body is the JSON null' do
        create_raw_hook_request('null')
        result = run(test)
        expect(result.result).to eq('fail')
        expect(result_messages.map(&:message)).to include('(Request 1) Request body is not a JSON object.')
      end

      it 'fails when the request body is not valid JSON' do
        create_raw_hook_request('')
        result = run(test)
        expect(result.result).to eq('fail')
        expect(result_messages.map(&:message)).to include(include('Request body contains invalid JSON.'))
      end

      it 'fails when the request has no fhirAuthorization' do
        create_raw_hook_request('{}')
        result = run(test)
        expect(result.result).to eq('fail')
        expect(result_messages.map(&:message))
          .to include('(Request 1) No `fhirAuthorization` field, so no scopes were granted.')
      end

      it 'fails when fhirAuthorization is not a JSON object' do
        create_raw_hook_request({ 'fhirAuthorization' => 'abc' }.to_json)
        result = run(test)
        expect(result.result).to eq('fail')
        expect(result_messages.map(&:message)).to include('(Request 1) `fhirAuthorization` is not a JSON object.')
      end

      it 'fails when fhirAuthorization has no scope' do
        create_raw_hook_request({ 'fhirAuthorization' => { 'access_token' => 'SAMPLE_TOKEN' } }.to_json)
        result = run(test)
        expect(result.result).to eq('fail')
        expect(result_messages.map(&:message))
          .to include('(Request 1) No `fhirAuthorization.scope` field, so no scopes were granted.')
      end

      it 'fails when the scope is not a string' do
        create_raw_hook_request({ 'fhirAuthorization' => { 'scope' => ['user/Patient.rs'] } }.to_json)
        result = run(test)
        expect(result.result).to eq('fail')
        expect(result_messages.map(&:message)).to include('(Request 1) `fhirAuthorization.scope` is not a string.')
      end

      it 'fails when no resource scopes are granted' do
        create_hook_request(scope: 'openid fhirUser')
        result = run(test)
        expect(result.result).to eq('fail')
        messages = result_messages.map(&:message)
        expect(messages)
          .to include('(Request 1) No resource scopes were granted in the `fhirAuthorization.scope` field.')
        expect(messages).to_not include(include('consistent level of scope'))
      end
    end

    it 'passes with a warning when all granted scopes use SMART v1 read interactions' do
      create_hook_request(scope: resource_scopes(us_core_3_resources, interaction: 'read'))
      result = run(test)
      expect(result.result).to eq('pass')
      expect(result_messages.map(&:message)).to include(include('SMART v1 `read` scope used'))
    end

    it 'passes with a warning when SMART v1 read and v2 rs scopes are mixed' do
      mixed_scope = "#{resource_scopes(us_core_3_resources.first(10), interaction: 'rs')} " \
                    "#{resource_scopes(us_core_3_resources.drop(10), interaction: 'read')}"
      create_hook_request(scope: mixed_scope)
      result = run(test)
      expect(result.result).to eq('pass')
      expect(result_messages.map(&:message)).to include(include('SMART v1 `read` scope used'))
    end

    it 'does not count a scope with an unrecognized access level as a resource scope' do
      scope = "#{resource_scopes(us_core_3_resources - ['Patient'])} user/Patient.view"
      create_hook_request(scope:)
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message))
        .to include(include('missing the following requested resource types: Patient'))
    end

    it 'does not count a scope with interactions out of cruds order as a resource scope' do
      scope = "#{resource_scopes(us_core_3_resources - ['Patient'])} user/Patient.sr"
      create_hook_request(scope:)
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message))
        .to include(include('missing the following requested resource types: Patient'))
    end

    it 'does not count a scope with a slash in the resource type as a resource scope' do
      create_hook_request(scope: "#{resource_scopes(us_core_3_resources)} user/Claim/Patient.rs")
      result = run(test)
      expect(result.result).to eq('pass')
    end

    it 'passes when RelatedPerson, which is not a US Core 3.1.1 type, is also granted' do
      create_hook_request(scope: resource_scopes(us_core_3_resources + ['RelatedPerson']))
      result = run(test)
      expect(result.result).to eq('pass')
    end

    it 'fails when an order type selected as supported is not granted' do
      create_hook_request(scope: resource_scopes(us_core_3_resources))
      result = run(test, order_types_supported: ['DeviceRequest', 'ServiceRequest'].to_json)
      expect(result.result).to eq('fail')
      order_message = result_messages.map(&:message).find { |m| m.include?('do not provide read access') }
      expect(order_message)
        .to include('"Order types supported by the CRD client" input: DeviceRequest, ServiceRequest.')
    end

    it 'passes when every order type is selected as supported and granted' do
      order_types = DaVinciCRDTestKit::ProfilesAndResourceTypes::ORDER_RESOURCE_TYPES
      create_hook_request(scope: resource_scopes((us_core_3_resources + order_types).uniq))
      result = run(test, order_types_supported: order_types.to_json)
      expect(result.result).to eq('pass')
    end

    it 'passes without order type scopes when no order type is selected as supported' do
      create_hook_request(scope: resource_scopes(us_core_3_resources))
      result = run(test, order_types_supported: [].to_json)
      expect(result.result).to eq('pass')
    end

    it 'fails when granted scopes mix user and patient levels' do
      half = us_core_3_resources.length / 2
      mixed_scope = [
        resource_scopes(us_core_3_resources.first(half), level: 'user'),
        resource_scopes(us_core_3_resources.last(us_core_3_resources.length - half), level: 'patient')
      ].join(' ')
      create_hook_request(scope: mixed_scope)
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message)).to include(include('did not use a consistent level of scope'))
    end

    it 'fails when granted scopes use an unexpected scope level' do
      create_hook_request(scope: resource_scopes(us_core_3_resources, level: 'system'))
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message)).to include(match(/Unexpected level for granted scopes.*system/))
    end

    it 'reports the request number when one of multiple requests fails' do
      create_hook_request(scope: resource_scopes(us_core_3_resources, level: 'user'))
      create_hook_request(scope: resource_scopes(us_core_3_resources, level: 'user', interaction: 'cruds'))
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message)).to include(match(/\(Request 2\).*create, update, or delete/))
    end
  end

  context 'with US Core 6 selected' do
    let(:test_session) { us_core_session(DaVinciCRDTestKit::CRDClientOptions::US_CORE_6) }

    it 'passes with valid user-level resource scopes' do
      create_hook_request(scope: resource_scopes(us_core_6_7_resources, level: 'user'))
      result = run(test)
      expect(result.result).to eq('pass')
    end

    it 'fails when US Core 3 resources are granted instead of US Core 6' do
      create_hook_request(scope: resource_scopes(us_core_3_resources))
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message)).to include(include('missing the following requested resource types'))
    end

    {
      'CRD request type' => ['Appointment', 'CommunicationRequest', 'DeviceRequest', 'NutritionOrder',
                             'VisionPrescription'],
      'must support reference target type' => ['Endpoint', 'HealthcareService', 'ImmunizationRecommendation']
    }.each do |kind, types|
      types.each do |type|
        it "passes when the #{kind} #{type} is also granted" do
          create_hook_request(scope: resource_scopes(us_core_6_7_resources + [type]))
          result = run(test)
          expect(result.result).to eq('pass')
        end
      end
    end

    it 'passes when a CRD request type is granted with only read access' do
      create_hook_request(scope: "#{resource_scopes(us_core_6_7_resources)} user/DeviceRequest.r")
      result = run(test)
      expect(result.result).to eq('pass')
    end

    it 'passes when an order type selected as supported is granted only read access' do
      create_hook_request(scope: "#{resource_scopes(us_core_6_7_resources)} user/DeviceRequest.r")
      result = run(test, order_types_supported: ['DeviceRequest'].to_json)
      expect(result.result).to eq('pass')
    end

    it 'fails when an order type selected as supported is granted search but not read access' do
      create_hook_request(scope: "#{resource_scopes(us_core_6_7_resources)} user/DeviceRequest.s")
      result = run(test, order_types_supported: ['DeviceRequest'].to_json)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message)).to include(match(/do not provide read access.*input: DeviceRequest\./))
    end

    it 'fails when an order type selected as supported is only granted through a granular scope' do
      create_hook_request(scope: "#{resource_scopes(us_core_6_7_resources)} user/DeviceRequest.rs?status=active")
      result = run(test, order_types_supported: ['DeviceRequest'].to_json)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message)).to include(match(/do not provide read access.*input: DeviceRequest\./))
    end

    it 'notes the search parameter restriction when an order type is only granted through a granular scope' do
      create_hook_request(scope: "#{resource_scopes(us_core_6_7_resources)} user/DeviceRequest.rs?status=active")
      run(test, order_types_supported: ['DeviceRequest'].to_json)
      order_message = result_messages.map(&:message).find { |m| m.include?('do not provide read access') }
      expect(order_message).to include('Scopes restricted by search parameters were granted for DeviceRequest')
    end

    it 'does not note a search parameter restriction when no restricted scope was granted for the order type' do
      create_hook_request(scope: "#{resource_scopes(us_core_6_7_resources)} user/DeviceRequest.s")
      run(test, order_types_supported: ['DeviceRequest'].to_json)
      order_message = result_messages.map(&:message).find { |m| m.include?('do not provide read access') }
      expect(order_message).to_not include('restricted by search parameters')
    end

    it 'passes with a warning when an order type selected as supported is granted a SMART v1 read scope' do
      create_hook_request(scope: "#{resource_scopes(us_core_6_7_resources)} user/DeviceRequest.read")
      result = run(test, order_types_supported: ['DeviceRequest'].to_json)
      expect(result.result).to eq('pass')
      expect(result_messages.map(&:type)).to include('warning')
    end

    it 'names the order types input by the title of the suite that imports the test' do
      imported_test = Class.new(described_class) do
        config(options: { hook_name: 'appointment-book', crd_interaction_group: 'appointment-book' },
               inputs: { order_types_supported: { title: 'Order types supported by the Health IT Module' } })
      end
      create_hook_request(scope: resource_scopes(us_core_6_7_resources))
      run(imported_test, order_types_supported: ['DeviceRequest'].to_json)
      messages = results_repo.current_results_for_test_session_and_runnables(test_session.id, [imported_test])
        .first.messages.map(&:message)
      expect(messages)
        .to include(include('"Order types supported by the Health IT Module" input: DeviceRequest.'))
    end

    it 'requires read and search for a selected order type that is also a US Core type' do
      scope = "#{resource_scopes(us_core_6_7_resources - ['ServiceRequest'])} user/ServiceRequest.r"
      create_hook_request(scope:)
      result = run(test, order_types_supported: ['ServiceRequest'].to_json)
      expect(result.result).to eq('fail')
      messages = result_messages.map(&:message)
      expect(messages).to include(match(/do not provide both read and search access.*ServiceRequest/))
      expect(messages).to_not include(include('do not provide read access'))
    end

    it 'does not report missing order types when a wildcard resource scope is granted' do
      create_hook_request(scope: 'user/*.rs')
      result = run(test, order_types_supported: ['DeviceRequest'].to_json)
      expect(result.result).to eq('fail')
      messages = result_messages.map(&:message)
      expect(messages).to include(include('wildcard'))
      expect(messages).to_not include(include('do not provide read access'))
    end

    it 'fails when a resource type that is neither US Core nor a CRD request type is granted' do
      create_hook_request(scope: resource_scopes(us_core_6_7_resources + ['DeviceRequest', 'Claim']))
      result = run(test)
      expect(result.result).to eq('fail')
      extra_message = result_messages.map(&:message).find { |m| m.include?('beyond what was requested') }
      expect(extra_message).to include('Claim')
      expect(extra_message).to_not include('DeviceRequest')
    end

    it 'passes when read and search are granted as separate scopes' do
      scope = "#{resource_scopes(us_core_6_7_resources, interaction: 'r')} " \
              "#{resource_scopes(us_core_6_7_resources, interaction: 's')}"
      create_hook_request(scope:)
      result = run(test)
      expect(result.result).to eq('pass')
    end

    it 'fails when a US Core resource type is granted read but not search' do
      scope = "#{resource_scopes(us_core_6_7_resources - ['Patient'])} user/Patient.r"
      create_hook_request(scope:)
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message))
        .to include(match(/do not provide both read and search access.*Patient/))
    end

    it 'fails when granted scopes include create, update, or delete access' do
      scope = "#{resource_scopes(us_core_6_7_resources - ['Patient'])} user/Patient.cruds"
      create_hook_request(scope:)
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message)).to include(match(%r{create, update, or delete.*user/Patient\.cruds}))
    end

    it 'fails when a CRD request type is granted write access' do
      create_hook_request(scope: "#{resource_scopes(us_core_6_7_resources)} user/DeviceRequest.cruds")
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message))
        .to include(match(%r{create, update, or delete.*user/DeviceRequest\.cruds}))
    end

    it 'fails when granted scopes use the SMART v1 write access level' do
      scope = "#{resource_scopes(us_core_6_7_resources - ['Patient'])} user/Patient.write user/Patient.read"
      create_hook_request(scope:)
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message)).to include(match(%r{create, update, or delete.*user/Patient\.write}))
    end

    it 'fails when granted scopes use the SMART v1 * access level' do
      scope = "#{resource_scopes(us_core_6_7_resources - ['Condition'])} user/Condition.*"
      create_hook_request(scope:)
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message)).to include(match(%r{create, update, or delete.*user/Condition\.\*}))
    end

    it 'fails when a wildcard resource scope is granted' do
      create_hook_request(scope: 'user/*.rs')
      result = run(test)
      expect(result.result).to eq('fail')
      expect(result_messages.map(&:message)).to include(match(%r{wildcard.*user/\*\.rs}))
    end

    it 'fails when a wildcard resource scope is granted along with the requested scopes' do
      create_hook_request(scope: "#{resource_scopes(us_core_6_7_resources)} user/*.*")
      result = run(test)
      expect(result.result).to eq('fail')
      messages = result_messages.map(&:message)
      expect(messages).to include(match(%r{wildcard.*user/\*\.\*}))
      expect(messages).to_not include(include('beyond what was requested'))
    end

    it 'fails when a US Core resource type is only granted through a granular scope' do
      scope = "#{resource_scopes(us_core_6_7_resources - ['Observation'])} " \
              'user/Observation.rs?category=http://terminology.hl7.org/CodeSystem/observation-category|laboratory'
      create_hook_request(scope:)
      result = run(test)
      expect(result.result).to eq('fail')
      missing_message = result_messages.map(&:message)
        .find { |m| m.include?('missing the following requested resource types') }
      expect(missing_message).to include('Observation')
      expect(missing_message).to include('search parameters')
    end
  end

  context 'with US Core 7 selected' do
    let(:test_session) { us_core_session(DaVinciCRDTestKit::CRDClientOptions::US_CORE_7) }

    it 'passes with valid user-level resource scopes' do
      create_hook_request(scope: resource_scopes(us_core_6_7_resources, level: 'user'))
      result = run(test)
      expect(result.result).to eq('pass')
    end

    it 'passes when the CRD request type Appointment is also granted' do
      create_hook_request(scope: resource_scopes(us_core_6_7_resources + ['Appointment']))
      result = run(test)
      expect(result.result).to eq('pass')
    end
  end

  describe 'when a crd_interaction_group is configured' do
    let(:test) do
      Class.new(described_class) do
        config(options: { hook_name: 'appointment-book', crd_interaction_group: 'some-group' })
      end
    end

    let(:test_session) { us_core_session(DaVinciCRDTestKit::CRDClientOptions::US_CORE_3) }

    it 'only loads requests tagged with both the hook name and group tag' do
      create_hook_request(scope: 'invalid-scopes', tags: ['appointment-book'])
      create_hook_request(scope: resource_scopes(us_core_3_resources), tags: ['appointment-book', 'some-group'])
      result = run(test)
      expect(result.result).to eq('pass')
    end
  end
end
