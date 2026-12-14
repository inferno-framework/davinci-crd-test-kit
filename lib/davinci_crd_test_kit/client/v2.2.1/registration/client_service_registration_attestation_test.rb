require_relative '../../client_wait_messages'
require_relative '../../client_input_helper'
require_relative '../../crd_client_options'

module DaVinciCRDTestKit
  module V221
    class CRDClientServiceRegistrationAttestation < Inferno::Test
      include ClientURLs
      include DaVinciCRDTestKit::ClientWaitMessages

      id :crd_v221_client_service_registration_attestation
      title "CRD client registers Inferno's simulated CRD servers"
      description %(
        Inferno simulates two CRD servers which can be discovered at the following endpoints:
        - Complete Prefetch Services Discovery Endpoint: #{ClientURLs.discovery_url}
        - Subset Prefetch Services Discovery Endpoint: #{ClientURLs.prefetch_subset_discovery_url}

        During this test, the tester will visually confirm that these two discovery endpoints
        have been registered by the CRD client as trusted CRD servers that can access the CRD client's
        FHIR server and that they have each been
        - Associated with a particular payer organization (used to check that the
          hook requests are sent by the CRD client to the appropriate payers based on
          the Patient's coverage).
        - Granted patient- or user-level read and search access to all US Core resource
          types in the selected US Core version (required to verify the CRD client's support
          of the US Core FHIR API and used to verify the `fhirAuthorization.scope`
          hook request field). Inferno also needs at least read access to the order types selected in the
          "#{ClientInputHelper::ORDER_TYPES_SUPPORTED_TITLE}" input, and to any other resource types that
          the CRD client intends to send or reference in hook invocations to Inferno.
          See the [CRD Test Kit wiki](#{CRDClientOptions::ACCESS_TOKEN_SCOPES_WIKI_URL}) for how to decide
          which scopes to grant.

        Testers can make hook requests during this test, but Inferno will never return
        a successful response while waiting here as hook requests are tested during other steps.
        Typical error responses include:
        - HTTP 422 (*Unprocessable Content*) - indicates that connectivity succeeded: Inferno recognized
          the request and associated it with this session, but will not return successful hook responses
          during this test.
        - HTTP 500 (*Internal Server Error*) - indicates that connectivity failed: Inferno was not able
          to associate the request with this session.
      )
      flag_as_visual_inspection
      flag_as_tester_initiated_exchange
      verifies_requirements 'cds-hooks_3.0.0-ballot@174'

      config options: { hook_requests_unavailable: true }

      input :cds_jwt_iss
      input :complete_prefetch_service_organization_id,
            title: 'Complete Prefetch Service Organization id',
            description: ClientInputHelper.service_organization_id_description(
              'complete', ClientURLs.discovery_url
            ),
            type: 'text',
            optional: true
      input :subset_prefetch_service_organization_id,
            title: 'Subset Prefetch Service Organization id',
            description: ClientInputHelper.service_organization_id_description(
              'subset', ClientURLs.prefetch_subset_discovery_url
            ),
            type: 'text',
            optional: true
      input :order_types_supported, **ClientInputHelper.order_types_supported_input
      output :attest_true_url
      output :attest_false_url

      def us_core_version
        case suite_options[:us_core_version]
        when CRDClientOptions::US_CORE_3
          'v3.1.1'
        when CRDClientOptions::US_CORE_6
          'v6.1.0'
        when CRDClientOptions::US_CORE_7
          'v7.0.0'
        end
      end

      def us_core_version_resource_types
        CRDClientOptions.us_core_resource_types(suite_options[:us_core_version]).join('`, `')
      end

      def required_order_resource_types
        CRDClientOptions.required_order_scope_resource_types(order_types_supported, suite_options[:us_core_version])
      end

      def optional_resource_types
        (CRDClientOptions.optional_scope_resource_types(suite_options[:us_core_version]) -
          required_order_resource_types).join('`, `')
      end

      def order_types_access_message
        return '' if required_order_resource_types.blank?

        ', as well as at least read access for the other order types that the CRD client supports ' \
          "(`#{required_order_resource_types.join('`, `')}`)"
      end

      def service_configuration_message(discovery_url, payer_id)
        <<~MESSAGE
          - **Discovery Endpoint**: `#{discovery_url}`
          - **Associated Payer**: #{payer_message(payer_id)}
          - **Access Scope**: Inferno has been granted patient- or user-level read and search access scopes for
                all US Core #{us_core_version} profiled resource types
                (`#{us_core_version_resource_types}`)#{order_types_access_message}.
                Read and search access may also be granted for other resource types that the CRD client will
                send or reference in hook requests (`#{optional_resource_types}`), but not for any
                other resource types. No create, update or delete access or wildcard (`*`) scopes are granted.
                See the [CRD Test Kit wiki](#{CRDClientOptions::ACCESS_TOKEN_SCOPES_WIKI_URL}) for details.
        MESSAGE
      end

      def payer_message(payer_id)
        if payer_id.present?
          'The CRD client will invoke these CRD services for patients with a coverage issued by ' \
            "the payer represented by `Organization/#{payer_id}`."
        else
          'Not configured.'
        end
      end

      run do
        identifier = cds_jwt_iss
        attest_true_url = resume_pass_url_for(identifier)
        attest_false_url = resume_fail_url_for(identifier)
        output(attest_true_url:)
        output(attest_false_url:)
        wait(
          identifier:,
          message: <<~MESSAGE
            #### Register Inferno's CRD Servers

            Set up the CRD client to connect to and trust Inferno's CRD servers
            and their services using the information below. Test connectivity
            if desired and then respond to the following statement as appropriate:

            I have visually confirmed that Inferno's CRD servers have been registered
            as trusted within the CRD client and granted the access described below.

            [Click here](#{attest_true_url}) if the above statement is **true**.

            [Click here](#{attest_false_url}) if the above statement is **false**.

            #### Trusted Endpoints Configuration

            *Complete Prefetch Services*:

            #{service_configuration_message(discovery_url, complete_prefetch_service_organization_id)}

            *Subset Prefetch Services*:

            #{service_configuration_message(prefetch_subset_discovery_url, subset_prefetch_service_organization_id)}

            #### Testing Connectivity

            Testers are not required to make hook requests during this test.
            However, testers may do so in order to confirm connectivity if desired.

            *Authentication and Identification*

            #{session_identification_message}

            *Responses*

            During this test, Inferno will always respond with an error to hook requests
            but the details of the error will indicate whether connectivity was successful:
            - HTTP 422 (*Unprocessable Content*) - indicates that connectivity succeeded:
              Inferno recognized the request and associated it with this session.
            - HTTP 500 (*Internal Server Error*) - indicates that connectivity failed:
              Inferno was not able to associate the request with this session.
          MESSAGE
        )
      end
    end
  end
end
