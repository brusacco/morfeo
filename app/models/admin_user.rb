# frozen_string_literal: true
# File: Admin User
#
# Defines the admin user implementation.
#

# AdminUser provides application behavior for this part of Morfeo.
#
class AdminUser < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :recoverable, :rememberable, :validatable
  has_many :templates
end
