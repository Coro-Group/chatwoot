require 'digest'
require 'base64'

# Decorate the existing outbound payload only. Never enqueue a message or
# persist a bearer token in the transcript, search index or webhook payload.
class Whatsapp::BookingReply
  ENGLISH = 'Hi Coro! Can you help me complete my booking?'.freeze
  ARABIC = 'مرحباً كورو! هل يمكنكم مساعدتي في إكمال حجزي؟'.freeze
  BOOKING = 'https://coro.ae/book?b=van'.freeze

  def self.call(message, body)
    return body unless enabled?(message) && staff_text?(message) && eligible_text?(body)

    opening = first_turn(message)
    return body unless recent_opening?(opening)

    decorate(body, opening.content.to_s, opening.source_id)
  rescue StandardError
    # A missing configuration or lookup failure must never interrupt delivery.
    body
  end

  def self.recent_opening?(opening)
    opening && opening.created_at > 23.hours.ago && opening.source_id.to_s.start_with?('wamid.')
  end

  def self.enabled?(message)
    message.inbox_id && ENV.fetch('WHATSAPP_BOOKING_INBOX_ID', '') == message.inbox_id.to_s
  end

  def self.staff_text?(message)
    return false unless message.outgoing? && !message.private? && message.content_type == 'text' && message.sender_type == 'User'
    return false if message.source_id.present?

    manual?(message)
  end

  def self.manual?(message)
    attributes = message.content_attributes.to_h
    extra = message.additional_attributes.to_h
    !(attributes['automation_rule_id'] || attributes['external_echo'] || extra['campaign_id'] || extra['template_params'])
  end

  def self.eligible_text?(body)
    body.present? && !body.match?(/CORO ADS|STOP ADS|#wa_reply=/i)
  end

  def self.first_turn(message)
    conversation = message.conversation
    return if conversation.contact_inbox_id.nil?

    threads = Conversation.where(contact_inbox_id: conversation.contact_inbox_id, inbox_id: message.inbox_id).select(:id)
    history = Message.where(conversation_id: threads, private: false).reorder(:id)
    # Use persisted order, not worker execution order. A second agent cannot
    # get a second link. Count earlier native replies and templates too.
    return unless history.where(message_type: [:outgoing, :template]).pick(:id) == message.id

    opening = history.incoming.first
    opening if opening && opening.conversation_id == conversation.id && opening.id < message.id
  end

  def self.decorate(body, greeting, source_id)
    return body unless greeting.start_with?(ENGLISH, ARABIC)

    arabic = greeting.start_with?(ARABIC)
    token = Base64.urlsafe_encode64(Digest::SHA256.digest("coro-wa-reply-v1:#{source_id}")[0, 18])
    url = "#{BOOKING}&src=wa#{'&lang=ar' if arabic}#wa_reply=#{token}"
    label = arabic ? 'أكمل حجزك هنا' : 'Continue your booking here'
    result = if body.match?(%r{https://coro\.ae/book\?b=van(?=\s|$)})
               body.sub(%r{https://coro\.ae/book\?b=van(?=\s|$)}, url)
             elsif body.match?(%r{https?://}i)
               body # Keep a staff-provided payment, appointment or custom link intact.
             else
               "#{body}\n\n#{label}\n#{url}"
             end
    result.length <= 4096 ? result : body
  end
end
