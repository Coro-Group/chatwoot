require 'rails_helper'

describe Whatsapp::BookingReply do
  subject(:result) { described_class.call(reply, body) }

  let(:body) { 'Happy to help!' }
  let(:conversation) { create(:conversation) }
  let(:greeting) { described_class::ENGLISH }
  let(:opening) do
    create(:message, conversation: conversation, inbox: conversation.inbox, message_type: :incoming,
                     source_id: 'wamid.synthetic', content: greeting)
  end
  let(:reply) { create(:message, conversation: conversation, inbox: conversation.inbox, message_type: :outgoing, content: body) }

  before do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with('WHATSAPP_BOOKING_INBOX_ID', '').and_return(conversation.inbox.id.to_s)
    opening
  end

  it 'adds one opaque link to the first public text only, without creating a second message' do
    reply
    expect { result }.not_to change(Message, :count)
    expect(result).to eq("#{body}\n\nContinue your booking here\nhttps://coro.ae/book?b=van&src=wa#wa_reply=1MWRocpiIBb2d51PnCHEkXlp")
    expect(reply.content).to eq(body)
    later = create(:message, conversation: conversation, inbox: conversation.inbox, message_type: :outgoing)
    expect(described_class.call(later, body)).to eq(body)
  end

  it 'ignores private notes when finding the first public reply' do
    create(:message, conversation: conversation, inbox: conversation.inbox, message_type: :outgoing, private: true)
    expect(result).to include('#wa_reply=')
  end

  it 'does not decorate a different inbox, automation, permission notice or custom URL' do
    expect(described_class.call(reply, 'YES CORO ADS')).to eq('YES CORO ADS')
    expect(described_class.call(reply, 'https://example.org')).to eq('https://example.org')
    reply.content_attributes = { 'automation_rule_id' => 1 }
    expect(described_class.call(reply, body)).to eq(body)
    reply.content_attributes = {}
    allow(ENV).to receive(:fetch).with('WHATSAPP_BOOKING_INBOX_ID', '').and_return('')
    expect(result).to eq(body)
  end

  it 'leaves long, stale and unrelated messages alone' do
    expect(described_class.call(reply, 'a' * 4096)).to eq('a' * 4096)
    opening.update_columns(content: 'Something else')
    expect(described_class.call(reply, body)).to eq(body)
    opening.update_columns(content: greeting, created_at: 25.hours.ago)
    expect(result).to eq(body)
  end

  it 'keeps delivery working if the lookup fails' do
    allow(described_class).to receive(:first_turn).and_raise(StandardError)
    expect(result).to eq(body)
  end

  it 'uses Arabic and replaces a bare booking address once' do
    opening.update_columns(content: described_class::ARABIC)
    expect(result).to include('أكمل حجزك هنا', '&lang=ar#wa_reply=')
    link = described_class.call(reply, described_class::BOOKING)
    expect(link.scan('https://').length).to eq(1)
    expect(link).to include('&lang=ar#wa_reply=')
  end
end
