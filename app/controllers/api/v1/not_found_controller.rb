# frozen_string_literal: true

module Api
  module V1
    class NotFoundController < ApplicationController
      def index
        render json: { error: 'not_found', message: 'unknown route' }, status: :not_found
      end
    end
  end
end
