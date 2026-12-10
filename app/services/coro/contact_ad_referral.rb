# Click-to-WhatsApp ads: the first message of a chat opened from a Meta ad carries a referral
# (message.content_attributes['referral'], stored by the WhatsApp Cloud and Twilio services). Its click id and
# ad are copied onto the contact's custom attributes, so the client can later be tied to the ad (Admin
# Essentials, Meta Conversions API). First touch wins: a contact that already has an ad keeps it.
#
# This fork does not sync contacts to Revenyu, so nothing maps these to a CRM lead's source or campaign yet
# (docs/CORO_AD_REFERRALS.md).
class Coro::ContactAdReferral
  ATTRIBUTES = {
    'ctwa_clid' => 'ctwa_clid',
    'source_id' => 'ad_source_id',
    'source_type' => 'ad_source_type',
    'source_url' => 'ad_source_url'
  }.freeze

  def initialize(message)
    @message = message
  end

  def perform
    return unless @message.incoming? && @message.sender.is_a?(Contact)

    found = ad_attributes
    return if found.empty?

    contact = @message.sender
    return if contact.custom_attributes.keys.intersect?(ATTRIBUTES.values)

    referral_at = (@message.created_at || Time.current).iso8601
    return if contact.update(custom_attributes: contact.custom_attributes.merge(found, 'ad_referral_at' => referral_at))

    # A contact that fails validation (duplicate numbers from archive imports) must never stop the message.
    Rails.logger.warn("Ad referral not saved on contact #{contact.id}: #{contact.errors.full_messages.join(', ')}")
  end

  private

  def ad_attributes
    referral = @message.content_attributes.with_indifferent_access[:referral]
    return {} unless referral.is_a?(Hash)

    referral = referral.with_indifferent_access
    ATTRIBUTES.each_with_object({}) do |(from, to), out|
      value = referral[from].to_s.strip
      out[to] = value.first(500) if value.present?
    end
  end
end
