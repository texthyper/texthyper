# Puts every message in an SES configuration set (which is what routes its
# events to SNS, and from there to the webhook and to Sessy) and tags it
# with the mailer and action, so the events can be told apart.
module SesConfigurable
  extend ActiveSupport::Concern

  included do
    class_attribute :ses_configuration_set_name, instance_writer: false
    default delivery_method_options: -> { ses_delivery_options }
  end

  class_methods do
    def ses_configuration_set(name)
      self.ses_configuration_set_name = name
    end
  end

  private

  def ses_delivery_options
    tags = { "mailer" => mailer_name.tr("/", "."), "action" => action_name.to_s }
    options = { email_tags: tags.map { |name, value| { name:, value: } } }
    options[:configuration_set_name] = ses_configuration_set_name if ses_configuration_set_name.present?
    options
  end
end
