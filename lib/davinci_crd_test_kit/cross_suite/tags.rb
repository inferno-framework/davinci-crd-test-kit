require 'digest'

module DaVinciCRDTestKit
  APPOINTMENT_BOOK_TAG = 'appointment-book'.freeze
  ENCOUNTER_START_TAG = 'encounter-start'.freeze
  ENCOUNTER_DISCHARGE_TAG = 'encounter-discharge'.freeze
  ORDER_DISPATCH_TAG = 'order-dispatch'.freeze
  ORDER_SELECT_TAG = 'order-select'.freeze
  ORDER_SIGN_TAG = 'order-sign'.freeze
  DISCOVERY_TAG = 'cds_discovery'.freeze
  ANY_HOOK_TAG = 'any_hook'.freeze
  CROSS_HOOK_ANALYSIS_TAG = 'cross_hook'.freeze
  DATA_FETCH_TAG = 'data_fetch'.freeze
  HOOK_DATA_FETCH_TAG = 'hook_data_fetch'.freeze
  PAYER_ORG_FETCH_TAG = 'payer_org'.freeze
  PARENT_LOCATION_FETCH_TAG = 'parent_location'.freeze
  HOOK_INSTANCE_TAG_PREFIX = 'hi_'.freeze
  HOOK_INSTANCE_DATA_FETCH_TAG_PREFIX = 'hi_data_fetch_'.freeze
  LONG_RUNNING_GROUP_TAG = 'long_running_request'.freeze
  UNKNOWN_CONTENT_GROUP_TAG = 'unknown_content_request'.freeze
  SELF_PAY_GROUP_TAG = 'self_pay_request'.freeze
  MULTIPLE_PAYERS_GROUP_TAG = 'multiple_payers_request'.freeze
  ACCESS_LEVEL_FULL_GROUP_TAG = 'access_level_full_request'.freeze
  ACCESS_LEVEL_LIMITED_GROUP_TAG = 'access_level_limited_request'.freeze
  ACCESS_LEVEL_TARGET_FETCH_TAG = 'access_level_target'.freeze
  DUPLICATED_HOOK_INSTANCE_TAG = 'duplicate_hook_instance'.freeze
  JWT_ID_TAG_PREFIX = 'jti_'.freeze
  DUPLICATED_JWT_ID_TAG = 'duplicate_jti'.freeze
  COVERAGE_INFO_DISABLED_TAG = 'coverage-info-disabled'.freeze
  TECHNICAL_ISSUES_TAG = 'technical-issues'.freeze
  NO_MEMBER_FOUND_TAG = 'no-member-found'.freeze
  COVERAGE_NOT_FOUND_TAG = 'coverage-not-found'.freeze
  NO_ACTIVE_COVERAGE_TAG = 'no-active-coverage'.freeze
  UNKNOWN_CONFIGURATION_TAG = 'unknown-configuration'.freeze
  UNKNOWN_CONTEXT_TAG = 'unknown-context'.freeze
  UNKNOWN_ELEMENT_TAG = 'unknown-element'.freeze

  ALL_HOOK_TAGS = [
    APPOINTMENT_BOOK_TAG,
    ENCOUNTER_START_TAG,
    ENCOUNTER_DISCHARGE_TAG,
    ORDER_DISPATCH_TAG,
    ORDER_SELECT_TAG,
    ORDER_SIGN_TAG
  ].freeze

  module TagMethods
    def hook_instance_tag(hook_instance)
      "#{HOOK_INSTANCE_TAG_PREFIX}#{hook_instance}"
    end

    def hook_instance_data_fetch_tag(hook_instance)
      "#{HOOK_INSTANCE_DATA_FETCH_TAG_PREFIX}#{hook_instance}"
    end

    # A `jti` can be any value of any length, so the tag holds a digest of it to fit the tag name column.
    # The JSON form keeps a number and the string of its digits apart.
    def jwt_id_tag(jti)
      "#{JWT_ID_TAG_PREFIX}#{Digest::SHA256.hexdigest(jti.to_json)}"
    end

    module_function :hook_instance_tag, :hook_instance_data_fetch_tag, :jwt_id_tag
  end
end
