# frozen_string_literal: true
# File: Application Mailer
#
# Defines the application mailer implementation.
#

# ApplicationMailer provides application behavior for this part of Morfeo.
#
class ApplicationMailer < ActionMailer::Base
  default from: 'from@example.com'
  layout 'mailer'
end
