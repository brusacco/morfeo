# frozen_string_literal: true
# File: Tag Authorizable
#
# Defines the tag authorizable implementation.
#

# TagAuthorizable Concern
# Provides authorization logic for tag-based controllers
#
# Usage:
#   class TagController < ApplicationController
#     include TagAuthorizable
#     before_action :set_tag
#     before_action :authorize_tag_access!, only: [:show, :comments, :report]
#   end
#
# IMPORTANT: You must call authorize_tag_access! AFTER set_tag
#
# Requirements:
#   - Controller must have @tag instance variable set before authorization
#   - Controller must have current_user available (via Devise)
#   - Controller must have @topicos set (user's topics)
#
# This concern checks:
#   1. Tag exists
#   2. Current user has access to at least one topic that uses this tag
module TagAuthorizable
  extend ActiveSupport::Concern

  private

  # Main authorization method
  # Checks if current user can access the tag
  # Performs authorize tag access! behavior.
  #
  # @return [Object] operation result.
  def authorize_tag_access!
    return if can_access_tag?

    handle_unauthorized_tag_access
  end

  # Check if user can access the tag
  # Tag is accessible if user has access to at least one topic that uses it
  # Performs can access tag? behavior.
  #
  # @return [Object] operation result.
  def can_access_tag?
    tag_exists? && user_has_tag_access?
  end

  # Check if tag exists
  # Performs tag exists? behavior.
  #
  # @return [Object] operation result.
  def tag_exists?
    @tag.present?
  end

  # Check if current user has access to at least one topic using this tag
  # User can access tag if ANY of their topics use this tag
  # Performs user has tag access? behavior.
  #
  # @return [Object] operation result.
  def user_has_tag_access?
    return false unless @tag.present?

    @tag.topics.where(status: true).merge(@topicos).exists?
  end

  # Handle unauthorized access
  # Override this method in controller for custom behavior
  # Performs handle unauthorized tag access behavior.
  #
  # @return [Object] operation result.
  def handle_unauthorized_tag_access
    redirect_to root_path, alert: 'No tienes acceso a este tag.'
  end
end
