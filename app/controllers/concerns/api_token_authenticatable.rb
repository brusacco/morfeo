# frozen_string_literal: true

module ApiTokenAuthenticatable
  extend ActiveSupport::Concern

  private

  def authenticate_editorial_api_token!
    expected_token = ENV['MOOPIO_EDITORIAL_API_TOKEN'].to_s
    provided_token = editorial_api_token

    return render_unauthorized unless expected_token.present?
    return render_unauthorized unless provided_token.present?
    return if ActiveSupport::SecurityUtils.secure_compare(expected_token, provided_token)

    render_unauthorized
  end

  def editorial_api_token
    api_key = request.headers['X-API-Key'].to_s.strip.presence
    return api_key if api_key

    authorization = request.headers['Authorization'].to_s
    authorization.delete_prefix('Bearer ').strip if authorization.start_with?('Bearer ')
  end

  def render_unauthorized
    render json: {
             error: 'unauthorized',
             message: 'A valid MOOPIO_EDITORIAL_API_TOKEN is required'
           },
           status: :unauthorized
  end
end
