<img src="https://avatars.githubusercontent.com/u/22528478?s=200&v=4" alt="Paubox" width="150px">

# Paubox Rails

This gem extends the [Paubox Ruby Gem](https://github.com/paubox/paubox-ruby) for use with ActionMailer in Ruby on Rails.

The Paubox Email API allows your application to send secure, HIPAA compliant email via Paubox and track deliveries and opens.

## Compatibility
This gem has been tested and confirmed working with Rails 4-6

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'paubox_rails'
```

And then execute:

    $ bundle

Or install it yourself as:

    $ gem install paubox_rails


### Getting Paubox API Credentials
You will need to have a Paubox account. You can [sign up here](https://www.paubox.com/pricing/paubox-email-api).

Once you have an account, follow the instructions on the Rest API dashboard to verify domain ownership and generate API credentials.

### Configuring API Credentials
Create a new file at config/initializers/paubox.rb and add the following.
```ruby
Paubox.configure do |config|
  config.api_key = ENV['PAUBOX_API_KEY']
end
```

Note: Keep your unencrypted API credentials out of version control. Set as environment variables in a file that's not checked into version control, such as config/application.yml or config/secrets.yml. Better yet, use Rails Encrypted Secrets.


### Setting ActionMailer Delivery Method

Add the following to the configuration block in config/application.rb or the desired environment config in config/environments (e.g. config/environments/production.rb for production.)
```ruby
config.action_mailer.delivery_method = :paubox
```

## Usage

You can use [Action Mailer](https://guides.rubyonrails.org/action_mailer_basics.html) as you normally would in a Rails app.

See the [Paubox Ruby Gem](https://github.com/Paubox/paubox-ruby) for more advanced usage examples.

## Allowing non-TLS message delivery with Action Mailer

Set ``allow_non_tls`` to true in the ``delivery_method_options`` hash argument and pass this into the mailer action.

For example:

```ruby
class UserMailer < ApplicationMailer
  def welcome_email
    @user = params[:user]
    @url  = user_url(@user)
    delivery_options = { allow_non_tls: true }
    mail(to: @user.email,
         subject: "Welcome!",
         delivery_method_options: delivery_options)
  end
end
```

## Scheduled send

Schedule messages for future delivery using `Paubox::Client` directly. The scheduled send methods are provided by the [Paubox Ruby gem](https://github.com/Paubox/paubox-ruby), which this gem depends on.

```ruby
client = Paubox::Client.new

message = Paubox::Message.new(
  from:         'sender@yourdomain.com',
  to:           ['recipient@example.com'],
  subject:      'Scheduled message',
  text_content: 'This will be delivered later.'
)

# Schedule a message
response = client.schedule_mail(message, '2025-12-25T15:00:00Z')
puts response['sourceTrackingId']

# Check status
status = client.get_scheduled(response['sourceTrackingId'])
puts status['state']          # "pending", "sent", "cancelled"

# Reschedule
client.reschedule(response['sourceTrackingId'], '2025-12-26T10:00:00Z')

# Cancel
client.cancel_scheduled(response['sourceTrackingId'])
```

`scheduled_at` must be an ISO 8601 UTC datetime string in the future and within 30 days.

## Paubox Forms

The gem includes a client for the [Paubox Forms API](https://docs.paubox.com/forms). The respondent-facing endpoints (fetching a form definition and submitting a response) are **public** — no API key or authentication is required. The form management endpoints (listing, creating, updating, exporting submissions, etc.) require a **scoped API key** — see [Authenticated usage](#authenticated-usage-form-management) below.

### Get form metadata

Retrieves a form's full definition (HTML, JSON schema, CSS, metadata).

```ruby
client = PauboxRails::Forms::Client.new
# or use the convenience factory:
client = PauboxRails::Forms.client

form = client.get_form('550e8400-e29b-41d4-a716-446655440000')
puts form['title']            # => "Patient Intake Form"
puts form['active']           # => true
puts form['submission_count'] # => 42
```

Raises `PauboxRails::Forms::NotFoundError` if the form UUID does not exist.

### Submit a form response

Submits a respondent's answers for a form. On success, Paubox stores the submission, increments the submission count, and emails recipients (if configured).

```ruby
client.submit_form(
  '550e8400-e29b-41d4-a716-446655440000',
  form_data: {
    first_name: 'Jane',
    last_name:  'Smith',
    email:      'jane@example.com'
  }
)
# => true
```

#### With file attachments

Attachments must be base64-encoded. Maximum request size is 250 MB.

```ruby
require 'base64'

client.submit_form(
  '550e8400-e29b-41d4-a716-446655440000',
  form_data: { first_name: 'Jane' },
  attachments: [
    {
      name:    'consent.pdf',
      content: Base64.strict_encode64(File.read('consent.pdf'))
    }
  ]
)
```

A form that requires hCaptcha takes a submission from code only with an API key: see [api.md](api.md#authentication).

Raises `PauboxRails::Forms::BadRequestError` on a 400 or 422 response, or `PauboxRails::Forms::NotFoundError` if the form is not found.

### Authenticated usage (form management)

The management endpoints require a Paubox API key scoped to **forms**. Generate a scoped API key from your Paubox dashboard and grant it the `forms` scope, then pass it to the client:

```ruby
client = PauboxRails::Forms.client(api_key: ENV['PAUBOX_FORMS_API_KEY'])
```

Or rely on the environment-variable fallback — the client reads `PAUBOX_FORMS_API_KEY` by default:

```ruby
client = PauboxRails::Forms.client
```

The key is sent as an `Authorization: Bearer` header. Calling an authenticated method without a key raises `PauboxRails::Forms::MissingApiKeyError` before any HTTP request is made. A missing or invalid key — including a key **without the `forms` scope** — is rejected with 401 and raises `PauboxRails::Forms::UnauthorizedError`; a 403 (`PauboxRails::Forms::ForbiddenError`) means the key is valid but its customer does not have access to the target form or customer.

Some examples:

```ruby
# List forms (customer_id is required; filtering, ordering, and pagination are optional)
result = client.list_forms(customer_id: 123, search: 'intake', order_by: 'updated_at', page: 1)
result['results'] # => array of forms

# Create a form
created = client.create_form(
  title:       'Patient Intake Form',
  form_json:   { fields: [{ name: 'first_name', type: 'text' }] },
  customer_id: 123,
  version:     1
)
created['id'] # => UUID of the new form

# List a form's submissions
client.list_submissions(form_id, page: 1, items: 25)

# Export submissions as CSV (raw string)
File.write('submissions.csv', client.submissions_csv(form_id))
```

Also available: `get_form_details`, `update_form`, `archive_form`, `unarchive_form`, `copy_form`, `form_stats`, and `submission_pdf`. See [api.md](api.md) for the full Forms API reference.

## Webhooks

A webhook endpoint is a URL you own that Paubox notifies when something happens. `PauboxRails::Webhooks` manages those subscriptions: which URL to notify, and for which events.

Build a client with an API key scoped for the events you want, or rely on the `PAUBOX_WEBHOOKS_API_KEY` environment variable:

```ruby
client = PauboxRails::Webhooks.client(api_key: ENV['PAUBOX_WEBHOOKS_API_KEY'])

# or, reading the environment variable itself:
client = PauboxRails::Webhooks.client
```

The key is sent as an `Authorization: Bearer` header — not the Email API's `Token token=`. Calling a method without one raises `PauboxRails::Webhooks::MissingApiKeyError` before any HTTP request is made. Unlike the Forms client, the base URL is overridable, via `base_url:` or `PAUBOX_WEBHOOKS_URL`, so staging QA does not require editing the gem.

Which events a key may subscribe to follows from its scopes. The SDK does not inspect them — the service refuses an event the key isn't scoped for with 403 (`ForbiddenError`), and an unrecognised event with 422.

**Available events**

| Event | Fires when |
| --- | --- |
| `forms.submission.created` | A form submission is received |
| `api_mail_log_delivered` | An Email API message is delivered |
| `api_mail_log_opened` | A delivered message is opened |
| `api_mail_log_temporary_failure` | Delivery fails temporarily |
| `api_mail_log_permanent_failure` | Delivery fails permanently |
| `email.inbound.received` | Inbound mail is received |

The four Email API events keep their legacy `api_mail_log_` names, so a receiver written
against the old Email API webhooks keeps working unchanged. Note these are the names on
the wire: `delivered` or `failed` on their own are rejected as unknown.

The SDK does not check these names. The catalog lives in the service, so an event added
later works here without upgrading the SDK.

### Creating a webhook endpoint

```ruby
endpoint = client.create_webhook_endpoint(
  target_url: 'https://example.com/paubox-webhook',
  events: ['forms.submission.created']
)

endpoint['id']             # UUID
endpoint['signing_secret'] # whsec_... — store this now
```

`signing_secret` is returned **once**, here. It is absent from `get_webhook_endpoint` and `list_webhook_endpoints`, and there is no way to read it back — recovering from a lost secret means deleting the endpoint and creating a new one. Use it to verify that deliveries really came from Paubox.

### Listing, fetching, updating and deleting

```ruby
# Returns the full document: "data" plus "page_info"
result = client.list_webhook_endpoints
result['page_info']['count'] # total matching, not the length of this page

client.list_webhook_endpoints(page: 2, items: 25)

client.get_webhook_endpoint('2ec66c21-bf48-48eb-8d28-f80b2d6b77c7')

# Only the keyword arguments you pass are sent
client.update_webhook_endpoint(endpoint_id, status: 'disabled')

client.delete_webhook_endpoint(endpoint_id)
```

Pausing deliveries without losing the subscription is what `disabled` is for; pass `active` to resume. Passing `events:` replaces the list rather than adding to it. Delete answers `204 No Content`, stops every event on that endpoint, and takes the signing secret with it.

### Error handling

Failures raise a `PauboxRails::Webhooks::Error` subclass chosen by status — `BadRequestError`, `UnauthorizedError`, `ForbiddenError`, `NotFoundError` — with the service's own message rather than a bare status:

```ruby
begin
  client.create_webhook_endpoint(target_url: url, events: ['forms.submission.created'])
rescue PauboxRails::Webhooks::Error => e
  e.message # "target_url: an endpoint already exists for this URL"
end
```

Two cases worth handling explicitly: subscribing a `target_url` that already has an endpoint comes back as 422, and an id that doesn't belong to your account is a 404 rather than a 403. An id that isn't a UUID raises `ArgumentError` locally, before any request is made.

See [api.md](api.md) for the full webhooks reference.

## Marketing: contacts, segments, broadcasts and more

Contacts, contact properties, imports, segments, topics, events, broadcasts, automations, exports, templates, suppressions, settings and the audit log are part of the Paubox Email API. `PauboxRails::Marketing::Client` calls them at `https://api.paubox.com/v1/email` with the same Email API key you set with `Paubox.configure` (a key with the `email_api` or `marketing` scope), so there is nothing extra to configure.

```ruby
client = PauboxRails::Marketing.client
# or
client = PauboxRails::Marketing.client(api_key: ENV['PAUBOX_API_KEY'])

contact = client.create_contact(email: 'jane@example.com', first_name: 'Jane')
contact['id'] # contact, segment, broadcast and similar creates return {"object", "id"}

client.get_contact('jane@example.com') # contacts can be addressed by id or email
client.update_contact('jane@example.com', properties: { plan: 'pro' })

segment = client.create_segment(name: 'Pro plan',
                                filter: { type: 'rule', field: 'contact.properties.plan',
                                          operator: 'eq', value: 'pro' })
client.add_form_to_segment(segment['id'], form_id)

broadcast = client.create_broadcast(segment_id: segment['id'], from: 'news@example.com',
                                    subject: 'What is new', html: '<p>Hi {{contact.first_name}}</p>')
client.send_broadcast(broadcast['id'], scheduled_at: 'in 2 hours')

client.send_event(event: 'plan_upgraded', email: 'jane@example.com', payload: { plan: 'pro' })

client.delete_contact('jane@example.com') # => {"object"=>"contact", "id"=>"...", "deleted"=>true}
```

Lists take `limit` (1-100), `after` and `before`, and return `{"object" => "list", "has_more", "data"}`:

```ruby
page = client.list_contacts(limit: 100)
page = client.list_contacts(limit: 100, after: page['data'].last['id']) if page['has_more']
```

Failures raise a `PauboxRails::Marketing::Error` subclass chosen by status (`BadRequestError`, `UnauthorizedError`, `ForbiddenError`, `NotFoundError`), carrying `status_code`, `name` (for example `conflict` or `validation_error`) and `response_body`. Auth failures on templates, template folders and suppressions come back as `{"errors": [{"code", "title", "details"}]}`; the error then carries the first entry's `title` as `name` and its `details` as the message.

See [api.md](api.md#email-api-marketing) for every method.

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/paubox/paubox-rails.


## License

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.

## Copyright
Copyright &copy; 2022, Paubox, Inc.
## 💬 Community & support

Questions, ideas, or want to share what you built? Join the **[Paubox Community](https://github.com/Paubox/community/discussions)** — the single home for discussions across every Paubox SDK and API.

🔐 Found a security issue? Email **devops@paubox.com** — please don't post it publicly.
