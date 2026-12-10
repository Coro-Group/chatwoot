# Click-to-WhatsApp ad referrals (Coro Inbox)

When a client opens a WhatsApp chat from a Meta click-to-WhatsApp ad, WhatsApp sends a `referral` with
their first message. Chatwoot already keeps it on that message (`messages.content_attributes.referral`,
WhatsApp Cloud and Twilio). Coro also copies the ad onto the contact, so the client can be tied to the ad
once they book and pay:

| Contact custom attribute | From the referral | What it is |
|---|---|---|
| `ctwa_clid` | `ctwa_clid` | Meta's click id for the ad click (for the Conversions API) |
| `ad_source_id` | `source_id` | The ad's id |
| `ad_source_type` | `source_type` | `ad` or `post` |
| `ad_source_url` | `source_url` | The ad or post the client tapped |
| `ad_referral_at` | (message time) | When the chat started from the ad |

First touch wins: a contact that already has these keeps them; a chat from a second ad changes nothing.
Code: `app/services/coro/contact_ad_referral.rb`, called from `Message#execute_after_create_commit_callbacks`.

## Not done here

- This fork does not sync contacts or conversations to Revenyu (there is no Revenyu CRM code in it), so
  nothing sets a lead's source to "Meta Ads" or its campaign from these attributes. When a Revenyu sync is
  added, map `ad_source_id` / `ctwa_clid` to the lead's source "Meta Ads" and campaign fields.
- Admin Essentials creates a client from a Coro Inbox chat (`api/coro-actions.js`, "Created from WhatsApp
  chat") without reading these attributes; it should copy them into the new owner's `attribution`.
