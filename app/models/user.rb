# frozen_string_literal: true
# File: User
#
# Defines the user implementation.
#

# User provides application behavior for this part of Morfeo.
#
class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :registerable, :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :recoverable, :rememberable, :validatable

  has_many :user_topics
  has_many :topics, through: :user_topics
end
