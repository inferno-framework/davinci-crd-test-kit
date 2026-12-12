require_relative 'attestation_instructions'

module DaVinciCRDTestKit
  module V221
    class CoverageBasedInvocationAttestationTest < Inferno::Test
      id :crd_v221_coverage_based_invocation_attestation
      ATTESTATION_TITLE = 'CRD client invokes hooks on multiple payers in parallel'.freeze
      title ATTESTATION_TITLE
      description %(
        During this test, the tester will confirm that the CRD client invokes hooks on multiple payer
        services in parallel and displays the results simultaneously if more than one invocation is needed
        based on the patient's active coverages. To see the specifics of the attested requirements, click
        the "View Specification Requirements" link for this test.
      )
      flag_as_attestation
      verifies_requirements 'hl7.fhir.us.davinci-crd_2.2.1@dev-32'
      input_instructions ATTESTATION_INPUT_INSTRUCTIONS

      input :coverage_based_invocation_attestation,
            title: ATTESTATION_TITLE,
            description: %(
              I attest that the CRD client invokes hooks on multiple payer services in
              parallel and displays the results simultaneously if more than one invocation
              is needed based on the patient's active coverages.
            ),
            type: 'radio',
            default: 'false',
            options: {
              list_options: [
                { label: 'Yes', value: 'true' },
                { label: 'No', value: 'false' }
              ]
            }
      input :coverage_based_invocation_attestation_note,
            title: 'Notes, if applicable:',
            type: 'textarea',
            optional: true

      run do
        if coverage_based_invocation_attestation_note.present?
          add_message(:info,
                      "Attestation notes: #{coverage_based_invocation_attestation_note}")
        end

        assert coverage_based_invocation_attestation == 'true'
      end
    end
  end
end
