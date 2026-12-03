# frozen_string_literal: true
# File: Api Token Authenticatable
#
# Defines the api token authenticatable implementation.
#

# ApiTokenAuthenticatable provides application behavior for this part of Morfeo.
#
module ApiTokenAuthenticatable
  extend ActiveSupport::Concern

  private

  # Performs authenticate editorial api token! behavior.
  #
  # @return [Object] operation result.
  def authenticate_editorial_api_token!
    expected_token = ENV['MOOPIO_EDITORIAL_API_TOKEN'].to_s
    provided_token = editorial_api_token

    return render_unauthorized unless expected_token.present?
    return render_unauthorized unless provided_token.present?
    return if ActiveSupport::SecurityUtils.secure_compare(expected_token, provided_token)

    render_unauthorized
  end

  # Performs editorial api token behavior.
  #
  # @return [Object] operation result.
  def editorial_api_token
    api_key = request.headers['X-API-Key'].to_s.strip.presence
    return api_key if api_key

    authorization = request.headers['Authorization'].to_s
    authorization.delete_prefix('Bearer ').strip if authorization.start_with?('Bearer ')
  end

  # Performs render unauthorized behavior.
  #
  # @return [Object] operation result.
  def render_unauthorized
    render json: {
             error: 'unauthorized',
             message: 'A valid MOOPIO_EDITORIAL_API_TOKEN is required'
           },
           status: :unauthorized
  end

  # Performs parse api date behavior.
  #
  # @param value [Object] argument supplied to the operation.
  # @param bound [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def parse_api_date(value, bound:)
    return if value.blank?

    if value.match?(/\A\d{4}-\d{2}-\d{2}\z/)
      date = Date.strptime(value, '%Y-%m-%d')
      return date.beginning_of_day.in_time_zone if bound == :from

      date.end_of_day.in_time_zone
    else
      Time.zone.parse(value)
    end
  rescue ArgumentError, TypeError
    nil
  end

  # Performs start time behavior.
  #
  # @return [Object] operation result.
  def start_time
    parse_api_date(params[:from], bound: :from) || Time.zone.at(0)
  end

  # Performs end time behavior.
  #
  # @return [Object] operation result.
  def end_time
    parse_api_date(params[:to], bound: :to) || Time.zone.now
  end

  # Performs per page behavior.
  #
  # @return [Object] operation result.
  def per_page
    [[strict_integer(params[:per_page], 25), 1].max, 100].min
  end

  # Performs offset behavior.
  #
  # @return [Object] operation result.
  def offset
    (current_page - 1) * per_page
  end

  # Performs current page behavior.
  #
  # @return [Object] operation result.
  def current_page
    [strict_integer(params[:page], 1), 1].max
  end

  # Performs strict integer behavior.
  #
  # @param value [Object] argument supplied to the operation.
  # @param default [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def strict_integer(value, default)
    Integer(value, 10)
  rescue ArgumentError, TypeError
    default
  end

  # Performs reject unknown api parameters! behavior.
  #
  # @param allowed [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def reject_unknown_api_parameters!(*allowed)
    unknown = request.query_parameters.keys.map(&:to_s) - allowed.map(&:to_s)
    return if unknown.empty?

    render json: {
             error: 'invalid_parameter',
             message: "Unknown query parameter(s): #{unknown.join(', ')}"
           },
           status: :unprocessable_entity
  end

  # Performs canonical tag name behavior.
  #
  # @param value [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def canonical_tag_name(value)
    return if value.blank?

    normalized = value.to_s.strip
    Tag.all.find do |tag|
      names = [tag.name, *tag.variations.to_s.split(',').map(&:strip)]
      names.compact.any? { |name| name.casecmp?(normalized) }
    end&.name
  end

  # Performs pagination meta behavior.
  #
  # @param count [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def pagination_meta(count)
    {
      page: current_page,
      per_page: per_page,
      count: count,
      total: 0
    }
  end
end
