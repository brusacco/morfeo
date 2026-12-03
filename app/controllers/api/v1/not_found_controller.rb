# frozen_string_literal: true
# File: Not Found Controller
#
# Defines the not found controller implementation.
#

# Api provides application behavior for this part of Morfeo.
#
module Api
  # V1 provides application behavior for this part of Morfeo.
  #
  module V1
    # NotFoundController provides application behavior for this part of Morfeo.
    #
    class NotFoundController < ApplicationController
      # Performs index behavior.
      #
      # @return [Object] operation result.
      def index
        render json: { error: 'not_found', message: 'unknown route' }, status: :not_found
      end
    end
  end
end
