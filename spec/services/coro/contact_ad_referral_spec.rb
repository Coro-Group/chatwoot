require 'rails_helper'

RSpec.describe Coro::ContactAdReferral do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account, custom_attributes: { 'branch' => 'flagship' }) }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:referral) do
    { 'ctwa_clid' => 'AfhcQdP2E4A8wWpeb1FqUzUi', 'source_id' => '52558118838064', 'source_type' => 'ad',
      'source_url' => 'https://fb.me/3TYpooaRT', 'headline' => 'Coro Flagship' }
  end

  it 'copies the ad click id and the ad onto the contact when a chat starts from an ad' do
    message = create(:message, account: account, conversation: conversation, inbox: conversation.inbox, sender: contact,
                               content_attributes: { referral: referral })

    expect(contact.reload.custom_attributes).to include(
      'branch' => 'flagship',
      'ctwa_clid' => 'AfhcQdP2E4A8wWpeb1FqUzUi',
      'ad_source_id' => '52558118838064',
      'ad_source_type' => 'ad',
      'ad_source_url' => 'https://fb.me/3TYpooaRT',
      'ad_referral_at' => message.created_at.iso8601
    )
    expect(contact.custom_attributes).not_to have_key('headline')
  end

  it 'keeps the first ad when a later message comes from another ad' do
    create(:message, account: account, conversation: conversation, inbox: conversation.inbox, sender: contact,
                     content_attributes: { referral: referral })
    create(:message, account: account, conversation: conversation, inbox: conversation.inbox, sender: contact,
                     content_attributes: { referral: { 'ctwa_clid' => 'SECOND', 'source_id' => '999', 'source_type' => 'ad' } })

    expect(contact.reload.custom_attributes).to include('ctwa_clid' => 'AfhcQdP2E4A8wWpeb1FqUzUi', 'ad_source_id' => '52558118838064')
  end

  it 'reads the referral whether its keys are strings or symbols (Twilio builds it with symbols)' do
    message = build(:message, account: account, conversation: conversation, inbox: conversation.inbox, sender: contact,
                              content_attributes: { referral: { ctwa_clid: 'TWILIO1', source_id: '777', source_type: 'ad' } })

    described_class.new(message).perform

    expect(contact.reload.custom_attributes).to include('ctwa_clid' => 'TWILIO1', 'ad_source_id' => '777', 'ad_source_type' => 'ad')
  end

  it 'changes nothing for messages without a referral or not from the contact' do
    create(:message, account: account, conversation: conversation, inbox: conversation.inbox, sender: contact)
    create(:message, account: account, conversation: conversation, inbox: conversation.inbox, message_type: :outgoing,
                     content_attributes: { referral: referral })

    expect(contact.reload.custom_attributes).to eq('branch' => 'flagship')
  end
end
