# frozen_string_literal: true
# File: Application Service
#
# Defines the application service implementation.
#

# app/services/application_service.rb
class ApplicationService
  # CACHE_RACE_CONDITION_TTL stores configuration or implementation state.
  #
  CACHE_RACE_CONDITION_TTL = 2.minutes

  # Performs call behavior.
  #
  # @param ... [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def self.call(...)
    new(...).call
    # rescue RestClient::ExceptionWithResponse => e
    #  OpenStruct.new({ success?: false, error: e.message })
  end

  # Performs handle error behavior.
  #
  # @param error [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def handle_error(error)
    OpenStruct.new({ success?: false, error: error })
  end

  # Performs handle success behavior.
  #
  # @param data [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def handle_success(data)
    # Support both old pattern (result.data) and new pattern (result.key)
    # Only splat if data is a Hash, otherwise just wrap it
    if data.is_a?(Hash)
      OpenStruct.new({ success?: true, data: data, **data })
    else
      OpenStruct.new({ success?: true, data: data })
    end
  end

  private

  # Performs fetch cached with race protection behavior.
  #
  # @param key [Object] argument supplied to the operation.
  # @param expires_in [Object] argument supplied to the operation.
  # @param block [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def fetch_cached_with_race_protection(key, expires_in:, &block)
    Rails.cache.fetch(key, expires_in: expires_in, race_condition_ttl: CACHE_RACE_CONDITION_TTL, &block)
  end
end
