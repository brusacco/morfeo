# frozen_string_literal: true
# File: Twitter Profile
#
# Defines the twitter profile implementation.
#

# TwitterProfile provides application behavior for this part of Morfeo.
#
class TwitterProfile < ApplicationRecord
  belongs_to :site, optional: true
  has_many :twitter_posts, dependent: :destroy

  validates :uid, presence: true
  validates :uid, uniqueness: true

  after_create :update_attributes
  after_update :update_site_image

  # Updates the Twitter profile's attributes based on the Twitter API data.
  # Can be called manually from admin interface.
  # Performs update from api behavior.
  #
  # @return [Object] operation result.
  def update_from_api
    response = TwitterServices::UpdateProfile.call(uid)
    if response.success?
      update!(response.data)
      update_site_image
      { success: true, message: 'Profile updated successfully' }
    else
      { success: false, message: "Error: #{response.error}" }
    end
  rescue StandardError => e
    { success: false, message: "Error: #{e.message}" }
  end

  private

  # Updates the Twitter profile's attributes based on the Twitter API data.
  # Performs update attributes behavior.
  #
  # @return [Object] operation result.
  def update_attributes
    response = TwitterServices::UpdateProfile.call(uid)
    update!(response.data) if response.success?
    update_site_image
  end

  # Updates the site's image based on the Twitter profile picture.
  # Performs update site image behavior.
  #
  # @return [Object] operation result.
  def update_site_image
    site.save_image(picture) if site.present? && picture.present?
  end
end
