# frozen_string_literal: true

module Api
  # Handle queries from 3rd party system about membership in the IUF
  class MembersController < ApplicationController
    NAME_PARAMS = %i[first_name last_name].freeze
    DATE_PARAMS = %i[birthdate eventdate].freeze

    skip_before_action :verify_authenticity_token
    before_action :skip_authorization
    before_action :validate_status_params, only: :status

    def status
      member = MemberFinder.find_paid(
        first_name: params[:first_name],
        last_name: params[:last_name],
        birthdate: params[:birthdate],
        eventdate: params[:eventdate]
      )

      if member
        render json: { member: true, iuf_member_id: format('IUF%<member_id>05d', member_id: member.iuf_id) }
      else
        render json: { member: false }
      end
    end

    private

    def validate_status_params
      errors = (NAME_PARAMS + DATE_PARAMS).filter_map { |name| param_error(name) }
      render json: { error: errors.join(', ') }, status: :bad_request if errors.any?
    end

    def param_error(name)
      value = params[name]
      return "#{name} is required" unless value.is_a?(String) && value.present?

      "#{name} is not a valid date" if DATE_PARAMS.include?(name) && !parseable_date?(value)
    end

    # Date.parse raises Date::Error, or ArgumentError for an overlong string
    def parseable_date?(value)
      Date.parse(value)
      true
    rescue ArgumentError
      false
    end

    def find_member(params)
      bday = Date.parse(params[:birthdate])

      Member.find_by(
        first_name: params[:first_name],
        last_name: params[:last_name],
        birthdate: bday
      )
    end
  end
end
