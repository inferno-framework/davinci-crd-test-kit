module DaVinciCRDTestKit
  module V221
    ATTESTATION_INPUT_INSTRUCTIONS = %(
      Testers are responsible for confirming that their system meets all requirements associated with a test
      before selecting "Yes" on the attestation input with the same name as the test. The text of the
      attested requirement(s) for each input can be reviewed by clicking the "View Specification Requirements" link
      in the "About" tab of the test with the same name.
    ).freeze

    # Shared behavior for attestation tests that accept a tester-provided notes input.
    module AttestationNotes
      def add_attestation_notes_message(note)
        add_message(:info, "Attestation notes: #{note}") if note.present?
      end
    end
  end
end
