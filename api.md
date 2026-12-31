# Paubox API Reference

This document covers the API endpoints exposed by `paubox-rails`. The gem wraps these Paubox services:

- **Email API** — authenticated, delegates to the [`paubox`](https://github.com/paubox/paubox_ruby) gem via ActionMailer
- **Forms API** — public respondent endpoints plus authenticated management endpoints, implemented directly in this gem
- **Email API: Marketing** — contacts, segments, topics, events, broadcasts, automations, imports, exports, templates, suppressions, settings and the audit log, implemented directly in this gem with the Email API key
- **Webhooks API** — authenticated subscription management, implemented directly in this gem

---

## Forms API

**Base URL:** `https://api.paubox.com/v1/forms`

### Authentication

Forms endpoints fall into two groups:

- **Public endpoints** — called on behalf of form respondents (fetching a form definition, submitting a response). No authentication is required, except to submit to a form that requires hCaptcha (below).
- **Protected endpoints** — form management, statistics, and submission retrieval. These require a **scoped Paubox API key** carrying the `forms` scope, sent as a Bearer token:

  ```
  Authorization: Bearer <api_key>
  ```

Generate a scoped API key from your Paubox dashboard and grant it the `forms` scope. In Ruby, pass the key when building the client:

```ruby
client = PauboxRails::Forms.client(api_key: ENV['PAUBOX_FORMS_API_KEY'])
```

Alternatively, `PauboxRails::Forms::Client.new` reads the `PAUBOX_FORMS_API_KEY` environment variable by default:

```ruby
client = PauboxRails::Forms::Client.new # api_key defaults to ENV['PAUBOX_FORMS_API_KEY']
```

The `PauboxRails::Forms.client` factory applies the same fallback when called without an `api_key:`.

Calling a protected method on a client with no API key raises `PauboxRails::Forms::MissingApiKeyError` before any HTTP request is made.

**Authentication error responses** (all protected endpoints)

| Status | Meaning | Ruby exception |
|--------|---------|----------------|
| 401    | Missing or invalid API key, **or** a key without the `forms` scope | `PauboxRails::Forms::UnauthorizedError` |
| 403    | The key is valid, but its customer does not have access to the target form or customer | `PauboxRails::Forms::ForbiddenError` |

Note that a key lacking the `forms` scope is rejected by the authentication layer with **401**, not 403. A 403 always means an ownership/access problem: the authenticated customer neither owns the resource nor has a relationship with the customer that does.

---

### GET `/public/form_data/{form_id}` — Get form metadata

**Public — no authentication required.**

Returns the full form definition for embedding and rendering.

**Path parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `form_id` | UUID string | Yes | UUID of the form to retrieve |

**Response — 200 OK**

```json
{
  "id":                          "550e8400-e29b-41d4-a716-446655440000",
  "title":                       "Patient Intake Form",
  "description":                 "Please complete before your appointment.",
  "form_json":                   {},
  "form_html":                   "<form>...</form>",
  "form_css":                    "form { font-family: sans-serif; }",
  "vanity_url":                  null,
  "version":                     1,
  "active":                      true,
  "customer_id":                 123,
  "signable":                    false,
  "signature_confirmation_label": null,
  "submission_count":            42,
  "type":                        null,
  "deleted":                     false,
  "archived":                    false,
  "created_at":                  "2024-01-15T10:30:00Z",
  "updated_at":                  "2024-06-01T08:00:00Z"
}
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 404    | Form not found |

**Ruby usage**

```ruby
client = PauboxRails::Forms.client
form = client.get_form('550e8400-e29b-41d4-a716-446655440000')
```

---

### POST `/api/forms/{form_id}/submissions` — Submit a form response

**Public — no authentication required.**

Stores a respondent's answers, increments the submission count, and emails recipients (if configured). Returns 201 with no body on success.

Maximum request size: **250 MB** (to support file attachments).

**Path parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `form_id` | UUID string | Yes | UUID of the form being submitted |

**Request body** (`application/json`)

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `form_data` | object | Yes | Key-value pairs matching the form's field schema |
| `attachments` | array | No | Optional file attachments (see below) |

**Attachment object**

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `name` | string | Yes | Filename (e.g. `"consent.pdf"`) |
| `content` | string | Yes | Base64-encoded file content |

**Example — text fields only**

```json
{
  "form_data": {
    "first_name": "Jane",
    "last_name":  "Smith",
    "email":      "jane@example.com"
  }
}
```

**Example — with file attachment**

```json
{
  "form_data": {
    "first_name": "Jane"
  },
  "attachments": [
    {
      "name":    "consent.pdf",
      "content": "JVBERi0xLjQ..."
    }
  ]
}
```

**Response — 201 Created** (no body)

**Error responses**

| Status | Meaning |
|--------|---------|
| 400    | Missing required `form_data` field |
| 404    | Form not found |
| 422    | The form requires hCaptcha (`"code": "captcha_required"`), or the submission is invalid |

**Forms that require hCaptcha:** only a person on the form page can pass that check. For such a form, `submit_form` sends the response with the client's API key instead (`api_key:` or `PAUBOX_FORMS_API_KEY`). The key needs the `forms` scope and access to the form, and is sent only when the form asks for it. Without such a key nothing is submitted, and the client raises `BadRequestError` with the response body.

**Ruby usage**

```ruby
client = PauboxRails::Forms.client

# Simple submission
client.submit_form(form_id, form_data: { first_name: 'Jane', email: 'jane@example.com' })

# With attachment
require 'base64'
client.submit_form(
  form_id,
  form_data:   { first_name: 'Jane' },
  attachments: [{ name: 'consent.pdf', content: Base64.strict_encode64(File.read('consent.pdf')) }]
)
```

---

### GET `/api/forms` — List forms

**Protected — requires API key.**

Returns a paginated list of forms for a customer.

**Query parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `customer_id` | integer | Yes | Customer whose forms to list. Must be the API key's own customer, or a customer related to it. The server authorizes the request against this value — omitting it is always rejected with 403 for API-key callers, so the Ruby client requires it. |
| `form_id` | UUID string | No | Filter to a single form |
| `search` | string | No | Search term matched against form titles **or descriptions** |
| `order` | string | No | `asc` or `desc` (default `desc`) |
| `order_by` | string | No | `title`, `updated_at`, `submission_count`, or `created_at` |
| `archived` | boolean | No | Filter by archived state |
| `active` | boolean | No | Filter by active state |
| `page` | integer | No | Page number (default 1) |
| `items` | integer | No | Items per page (default 50, capped at 100 by the server) |

Only parameters you pass are included in the request.

**Response — 200 OK**

```json
{
  "results": [
    {
      "id":    "550e8400-e29b-41d4-a716-446655440000",
      "title": "Patient Intake Form",
      "...":   "..."
    }
  ],
  "page_info": {
    "count": 12,
    "pages": 1,
    "page":  1,
    "items": 50
  }
}
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 400    | Invalid query parameter |
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | `customer_id` omitted, or the key's customer cannot access the requested customer |

**Ruby usage**

```ruby
client = PauboxRails::Forms.client(api_key: ENV['PAUBOX_FORMS_API_KEY'])

client.list_forms(customer_id: 123)
client.list_forms(customer_id: 123, search: 'intake', order_by: 'updated_at', order: 'desc')
client.list_forms(customer_id: 123, active: true, page: 2, items: 25)
```

---

### POST `/api/forms` — Create a form

**Protected — requires API key.**

Creates a new form and returns its UUID.

**Request body** (`application/json`)

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `title` | string | Yes | Form title |
| `form_json` | object | Yes | Form field schema |
| `customer_id` | integer | Yes | Customer the form belongs to |
| `version` | integer | Yes | Form schema version |
| `description` | string | No | Form description |
| `form_html` | string | No | Rendered form HTML |
| `form_css` | string | No | Form stylesheet |
| `recipient` | string | No | Email address notified on submission |
| `signable` | boolean | No | Whether the form supports signatures |
| `signature_confirmation_label` | string | No | Label shown next to the signature confirmation |
| `subscription_list_id` | string | No | Legacy Paubox Marketing subscription list to add respondents to. Still honoured for forms already linked this way; link new forms to a Marketing segment with `POST https://api.paubox.com/v1/email/segments/{id}/forms` instead |
| `type` | string | No | Form type |
| `active` | boolean | No | Whether the form is active |
| `submission_count` | integer | No | Initial submission count |

Optional fields you don't pass are omitted from the request body (`false` values are kept).

**Response — 200 OK**

```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000"
}
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 400    | Malformed JSON body |
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | The key's customer cannot access the target `customer_id` |
| 422    | Missing or mistyped required field (body fails validation) |

Both 400 and 422 raise `PauboxRails::Forms::BadRequestError` in Ruby.

**Ruby usage**

```ruby
result = client.create_form(
  title:       'Patient Intake Form',
  form_json:   { fields: [{ name: 'first_name', type: 'text' }] },
  customer_id: 123,
  version:     1,
  description: 'Please complete before your appointment.',
  recipient:   'intake@clinic.example.com'
)
result['id'] # => "550e8400-e29b-41d4-a716-446655440000"
```

---

### GET `/api/forms/{form_id}` — Get form details

**Protected — requires API key.**

Returns the full form record. Unlike the public `get_form`, this endpoint is authenticated and wraps the form in a `data` key.

**Path parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `form_id` | UUID string | Yes | UUID of the form to retrieve |

**Response — 200 OK**

```json
{
  "data": {
    "id":    "550e8400-e29b-41d4-a716-446655440000",
    "title": "Patient Intake Form",
    "...":   "..."
  }
}
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | The key's customer cannot access this form |
| 500    | Form not found (the API currently returns 500, not 404, for a missing form — raises the generic `PauboxRails::Forms::Error`) |

**Ruby usage**

```ruby
details = client.get_form_details('550e8400-e29b-41d4-a716-446655440000')
details['data']['title'] # => "Patient Intake Form"
```

---

### PUT `/api/forms/{form_id}` — Update a form

**Protected — requires API key.**

PATCH-style update: only the attributes you pass are sent in the request body, so unmentioned attributes are left unchanged. The server treats a JSON `null` exactly like an omitted key ("leave unchanged"), so **fields cannot be cleared via this endpoint** — the Ruby client drops `nil` values from the payload rather than sending a `null` that would do nothing.

**Path parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `form_id` | UUID string | Yes | UUID of the form to update |

**Request body** (`application/json`) — all fields optional

| Field | Type | Description |
|-------|------|-------------|
| `title` | string | Form title |
| `description` | string | Form description |
| `form_json` | object | Form field schema |
| `vanity_url` | string | Custom URL slug |
| `recipient` | string | Email address notified on submission |
| `active` | boolean | Whether the form is active |
| `subscription_list_id` | string | Legacy Paubox Marketing subscription list to add respondents to. Still honoured for forms already linked this way; link new forms to a Marketing segment with `POST https://api.paubox.com/v1/email/segments/{id}/forms` instead |

Keys outside this list, and keys with `nil` values, are silently dropped by the client.

**Response — 200 OK**

```json
{
  "detail":  "Form updated successfully",
  "form_id": "550e8400-e29b-41d4-a716-446655440000"
}
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | The key's customer cannot access this form |
| 404    | Form not found |
| 422    | Mistyped attribute value (body fails validation; raises `BadRequestError` in Ruby) |

**Ruby usage**

```ruby
client.update_form(form_id, title: 'Updated Intake Form', active: false)
```

---

### POST `/api/forms/{form_id}/archive` — Archive a form

**Protected — requires API key.**

Archives the form. The request has no body.

**Path parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `form_id` | UUID string | Yes | UUID of the form to archive |

**Response — 200 OK**

```json
{
  "detail": "Form archived."
}
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | The key's customer cannot access this form |

Note: archiving a nonexistent form id is **not** an error — the server runs an unconditional update and still responds 200 `{"detail": "Form archived."}`.

**Ruby usage**

```ruby
client.archive_form(form_id)
```

---

### POST `/api/forms/{form_id}/unarchive` — Unarchive a form

**Protected — requires API key.**

Restores an archived form. The request has no body.

**Path parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `form_id` | UUID string | Yes | UUID of the form to unarchive |

**Response — 200 OK**

```json
{
  "detail": "Form unarchived."
}
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | The key's customer cannot access this form |

Note: unarchiving a nonexistent form id is **not** an error — the server runs an unconditional update and still responds 200 `{"detail": "Form unarchived."}`.

**Ruby usage**

```ruby
client.unarchive_form(form_id)
```

---

### POST `/api/forms/copy` — Copy a form

**Protected — requires API key.**

Duplicates an existing form under a new title and returns the full new form.

**Request body** (`application/json`)

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `form_id` | UUID string | Yes | UUID of the form to copy |
| `title` | string | Yes | Title for the new copy |

**Response — 200 OK** — the full new form object

```json
{
  "id":    "7c9e6679-7425-40de-944b-e07fc1f90ae7",
  "title": "Patient Intake Form (Copy)",
  "...":   "..."
}
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | The key's customer cannot access the source form |
| 404    | Source form not found |
| 422    | Missing `form_id` or `title` (body fails validation; raises `BadRequestError` in Ruby) |

**Ruby usage**

```ruby
new_form = client.copy_form(form_id, title: 'Patient Intake Form (Copy)')
new_form['id'] # => UUID of the copy
```

---

### GET `/api/forms/stats` — Form statistics

**Protected — requires API key.**

Returns aggregate form statistics. Defaults to the API key's customer when `customer_id` is not given.

**Query parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `customer_id` | integer | No | Customer to report on (defaults to the key's customer) |

**Response — 200 OK**

```json
{
  "active_form_count":        8,
  "total_submission_count":   1250,
  "submissions_last_7_days":  37
}
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | The key's customer cannot access the requested customer |

**Ruby usage**

```ruby
stats = client.form_stats
stats['active_form_count'] # => 8
```

---

### GET `/api/forms/{form_id}/submissions` — List submissions

**Protected — requires API key.**

Returns a paginated list of submissions for a form.

**Path parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `form_id` | UUID string | Yes | UUID of the form |

**Query parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `page` | integer | No | Page number |
| `items` | integer | No | Items per page (capped at 100 by the server) |
| `order` | string | No | `asc` or `desc` |
| `order_by` | string | No | `submitter_email` or `created_at` |
| `submission_id` | UUID string | No | Filter to a single submission |

Only parameters you pass are included in the request.

**Response — 200 OK**

```json
{
  "data": [
    {
      "id":              "9b2f1c3a-1111-2222-3333-444455556666",
      "submitter_email": "jane@example.com",
      "form_data":       {},
      "created_at":      "2024-06-01T08:00:00Z"
    }
  ],
  "total": 42,
  "page":  1,
  "items": 50
}
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | The key's customer cannot access this form |
| 404    | Form not found |

**Ruby usage**

```ruby
client.list_submissions(form_id)
client.list_submissions(form_id, page: 2, items: 25, order_by: 'created_at', order: 'asc')
```

---

### GET `/api/forms/{form_id}/submissions/submission-csv` — Export submissions as CSV

**Protected — requires API key.**

Exports all submissions for a form (or a single submission) as CSV. The response is `text/csv`, so the client returns the **raw response body string** — it is not JSON-parsed.

**Path parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `form_id` | UUID string | Yes | UUID of the form |
| `submission_id` | UUID string | No | Appended as `/submission-csv/{submission_id}` to export a single submission |

**Response — 200 OK** (`text/csv`)

```csv
first_name,last_name,email,created_at
Jane,Smith,jane@example.com,2024-06-01T08:00:00Z
```

**Error responses**

| Status | Meaning |
|--------|---------|
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | The key's customer cannot access this form |
| 404    | Form not found |

**Ruby usage**

```ruby
csv = client.submissions_csv(form_id)                                  # all submissions
csv = client.submissions_csv(form_id, submission_id: submission_id)   # single submission
File.write('submissions.csv', csv)
```

---

### GET `/api/forms/{form_id}/submissions/{submission_id}/submission-pdf` — Download a submission as PDF

**Protected — requires API key.**

Renders a single submission as a PDF. The response is `application/pdf`, so the client returns the **raw binary body string** — it is not JSON-parsed.

**Path parameters**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `form_id` | UUID string | Yes | UUID of the form |
| `submission_id` | UUID string | Yes | UUID of the submission |

**Response — 200 OK** (`application/pdf`, binary body)

**Error responses**

| Status | Meaning |
|--------|---------|
| 401    | Missing or invalid API key, or key without the `forms` scope |
| 403    | The key's customer cannot access this form |
| 500    | Form or submission not found (the API currently returns 500, not 404, for a missing record — raises the generic `PauboxRails::Forms::Error`) |

**Ruby usage**

```ruby
pdf = client.submission_pdf(form_id, submission_id)
File.binwrite('submission.pdf', pdf)
```

---

## Email API

Email delivery is handled transparently by ActionMailer using the `:paubox` delivery method. There is no direct HTTP interaction in this gem — all email API calls are delegated to the [`paubox`](https://github.com/paubox/paubox_ruby) gem.

See the [Paubox Ruby gem documentation](https://github.com/paubox/paubox_ruby) for the full Email API reference, including message status tracking and templated messages.

---

## Email API: Marketing

Contacts, contact properties, imports, segments, topics, events, broadcasts, automations, exports, templates, suppressions, settings and the audit log are part of the Paubox Email API. `PauboxRails::Marketing::Client` calls them directly over `Net::HTTP`, like the Forms and Webhooks clients.

**Base URL:** `https://api.paubox.com/v1/email`, the same base the Email API uses for sending. Overridable with `base_url:`.

### Authentication

The Email API key, sent the same way the `paubox` gem sends it for email:

```
Authorization: Token token=<api_key>
```

A key with the `email_api` or `marketing` scope works. There is no separate key: by default the client uses the key set with `Paubox.configure`.

```ruby
client = PauboxRails::Marketing.client # uses Paubox.configuration.api_key
client = PauboxRails::Marketing.client(api_key: ENV['PAUBOX_API_KEY'])
```

### Conventions

- Request bodies are hashes, sent as snake_case JSON. Timestamps are RFC 3339 strings and ids are UUIDs.
- Every method returns the parsed JSON response as a Hash (`nil` if a success response has no body).
- Creates and updates on contacts, contact properties, segments, topics, events, broadcasts and automations return `{"object" => "<type>", "id" => "<id>"}`. Templates, template folders and suppressions return the whole object from creates and updates (201 on create), `create_export` returns the whole export (202) and `create_contact_import` / `upload_contact_import` return the whole import (201). Deletes return `{"object" => "<type>", "id" => "<id>", "deleted" => true}`. Status changes (send, cancel, stop) return the new status; starting an import returns the import; settings return the whole settings object.
- Lists return `{"object" => "list", "has_more" => true|false, "data" => [...]}`, newest first.
- A contact can be addressed by id or email, an event definition by id or name, a template by id or alias, and a suppression by id or email. Identifiers are percent-encoded, so a space is sent as `%20` and a `/` or `?` in one can't change the path. A `nil`, empty, `.` or `..` identifier raises `ArgumentError` before any request is made.

### Paging

Every `list_*` method takes a params hash. Pass `limit` (1-100, default 20), and either `after` (the `id` of the last item you have, for the next page) or `before` (the `id` of the first item, for the previous page). Other filters go in the same hash; `nil` values are dropped and arrays are sent comma-separated.

```ruby
page = client.list_contacts(limit: 100)
while page['has_more']
  page = client.list_contacts(limit: 100, after: page['data'].last['id'])
end
```

### Methods

| Method | Request |
| --- | --- |
| **Contacts** | |
| `list_contacts(params = {})` | `GET /contacts` (`segment_id`, `search`, `deleted`, `status`, paging) |
| `create_contact(attrs)` | `POST /contacts` |
| `get_contact(contact)` | `GET /contacts/{contact}` |
| `update_contact(contact, attrs)` | `PATCH /contacts/{contact}` |
| `delete_contact(contact)` | `DELETE /contacts/{contact}` |
| `restore_contact(contact)` | `POST /contacts/{contact}/restore` |
| `list_contact_segments(contact, params = {})` | `GET /contacts/{contact}/segments` |
| `add_contact_to_segment(contact, segment_id)` | `POST /contacts/{contact}/segments/{segment_id}` |
| `remove_contact_from_segment(contact, segment_id)` | `DELETE /contacts/{contact}/segments/{segment_id}` |
| `list_contact_topics(contact, params = {})` | `GET /contacts/{contact}/topics` |
| `update_contact_topics(contact, topics)` | `PATCH /contacts/{contact}/topics` |
| `list_contact_activity(contact, params = {})` | `GET /contacts/{contact}/activity` |
| `get_contact_engagement(contact)` | `GET /contacts/{contact}/engagement` |
| `list_contact_consent_history(contact, params = {})` | `GET /contacts/{contact}/consent-history` |
| **Contact properties** | |
| `list_contact_properties(params = {})` | `GET /contact-properties` |
| `create_contact_property(attrs)` | `POST /contact-properties` |
| `get_contact_property(id)` | `GET /contact-properties/{id}` |
| `update_contact_property(id, attrs)` | `PATCH /contact-properties/{id}` |
| `delete_contact_property(id)` | `DELETE /contact-properties/{id}` |
| **Contact imports** | |
| `list_contact_imports(params = {})` | `GET /contacts/imports` |
| `create_contact_import(attrs)` | `POST /contacts/imports` (JSON: returns a presigned upload URL) |
| `upload_contact_import(file, params = {})` | `POST /contacts/imports` (multipart, up to 200 MB, starts at once) |
| `get_contact_import(id)` | `GET /contacts/imports/{id}` |
| `preview_contact_import(id)` | `GET /contacts/imports/{id}/preview` |
| `start_contact_import(id, attrs)` | `POST /contacts/imports/{id}/start` |
| **Segments** | |
| `list_segments(params = {})` | `GET /segments` |
| `create_segment(attrs)` | `POST /segments` |
| `preview_segment(attrs)` | `POST /segments/preview` |
| `get_segment_metrics(params = {})` | `GET /segments/metrics` |
| `get_segment(id)` | `GET /segments/{id}` |
| `update_segment(id, attrs)` | `PATCH /segments/{id}` |
| `delete_segment(id)` | `DELETE /segments/{id}` |
| `list_segment_contacts(id, params = {})` | `GET /segments/{id}/contacts` |
| `add_form_to_segment(id, form_id)` | `POST /segments/{id}/forms` |
| `remove_form_from_segment(id, form_id)` | `DELETE /segments/{id}/forms/{form_id}` |
| **Topics** | |
| `list_topics(params = {})` | `GET /topics` |
| `create_topic(attrs)` | `POST /topics` |
| `get_topic(id)` | `GET /topics/{id}` |
| `update_topic(id, attrs)` | `PATCH /topics/{id}` |
| `delete_topic(id)` | `DELETE /topics/{id}` |
| **Events** | |
| `list_events(params = {})` | `GET /events` |
| `create_event(attrs)` | `POST /events` |
| `send_event(attrs)` | `POST /events/send` |
| `get_event(event)` | `GET /events/{id}` |
| `update_event(event, attrs)` | `PATCH /events/{id}` |
| `delete_event(event)` | `DELETE /events/{id}` |
| **Broadcasts** | |
| `list_broadcasts(params = {})` | `GET /broadcasts` |
| `create_broadcast(attrs)` | `POST /broadcasts` (always a draft) |
| `get_broadcast_metrics(params = {})` | `GET /broadcasts/metrics` |
| `get_broadcast(id)` | `GET /broadcasts/{id}` |
| `update_broadcast(id, attrs)` | `PATCH /broadcasts/{id}` |
| `delete_broadcast(id)` | `DELETE /broadcasts/{id}` |
| `duplicate_broadcast(id)` | `POST /broadcasts/{id}/duplicate` |
| `get_broadcast_audience(id)` | `GET /broadcasts/{id}/audience` |
| `preview_broadcast(id, attrs = {})` | `POST /broadcasts/{id}/preview` |
| `test_broadcast(id, attrs)` | `POST /broadcasts/{id}/test` |
| `send_broadcast(id, attrs = {})` | `POST /broadcasts/{id}/send` |
| `cancel_broadcast(id)` | `POST /broadcasts/{id}/cancel` |
| `list_broadcast_recipients(id, type, params = {})` | `GET /broadcasts/{id}/recipients` (`type` is required) |
| `list_broadcast_clicked_links(id, params = {})` | `GET /broadcasts/{id}/clicked-links` |
| **Automations** | |
| `list_automations(params = {})` | `GET /automations` |
| `create_automation(attrs)` | `POST /automations` (always `disabled`) |
| `get_automation_metrics(params = {})` | `GET /automations/metrics` |
| `get_automation(id)` | `GET /automations/{id}` |
| `update_automation(id, attrs)` | `PATCH /automations/{id}` |
| `delete_automation(id)` | `DELETE /automations/{id}` |
| `duplicate_automation(id)` | `POST /automations/{id}/duplicate` |
| `stop_automation(id, attrs = {})` | `POST /automations/{id}/stop` |
| `list_automation_runs(id, params = {})` | `GET /automations/{id}/runs` |
| `get_automation_run(id, run_id)` | `GET /automations/{id}/runs/{run_id}` |
| **Exports** | |
| `list_exports(params = {})` | `GET /exports` |
| `create_export(attrs)` | `POST /exports` |
| `get_export(id)` | `GET /exports/{id}` |
| **Audit log** | |
| `list_audit_log(params = {})` | `GET /audit-log` |
| **Settings** | |
| `get_settings` | `GET /settings` |
| `update_settings(attrs)` | `PATCH /settings` |
| **Templates** | |
| `list_templates(params = {})` | `GET /templates` |
| `create_template(attrs)` | `POST /templates` |
| `get_template(template)` | `GET /templates/{template}` |
| `update_template(template, attrs)` | `PATCH /templates/{template}` |
| `delete_template(template)` | `DELETE /templates/{template}` |
| `publish_template(template)` | `POST /templates/{template}/publish` |
| `duplicate_template(template)` | `POST /templates/{template}/duplicate` |
| `render_template(template, attrs = {})` | `POST /templates/{template}/render` |
| `revert_template(template, version_id)` | `POST /templates/{template}/revert` |
| `list_template_versions(template, params = {})` | `GET /templates/{template}/versions` |
| `get_template_version(template, version_id)` | `GET /templates/{template}/versions/{version_id}` |
| `list_template_folders(params = {})` | `GET /template-folders` |
| `create_template_folder(attrs)` | `POST /template-folders` |
| `get_template_folder(id)` | `GET /template-folders/{id}` |
| `update_template_folder(id, attrs)` | `PATCH /template-folders/{id}` |
| `delete_template_folder(id)` | `DELETE /template-folders/{id}` |
| **Suppressions** | |
| `list_suppressions(params = {})` | `GET /suppressions` |
| `create_suppression(attrs)` | `POST /suppressions` |
| `get_suppression(suppression)` | `GET /suppressions/{suppression}` |
| `delete_suppression(suppression)` | `DELETE /suppressions/{suppression}` |
| `add_suppressions(emails)` | `POST /suppressions/batch/add` |
| `remove_suppressions(emails: nil, ids: nil)` | `POST /suppressions/batch/remove` (exactly one of the two) |

`/templates` is the Email API's versioned template resource; the older `/dynamic_templates` endpoints stay in the `paubox` gem. Brands and the unsubscribe page logo upload are not available at the public base URL yet, so they have no methods.

### Examples

```ruby
client.create_contact_property(key: 'plan', type: 'string', fallback_value: 'free')
client.create_contact(email: 'jane@example.com', first_name: 'Jane')
client.update_contact('jane@example.com', properties: { plan: 'pro' })

topic = client.create_topic(name: 'Product news', default_subscription: 'opt_in')
client.update_contact_topics('jane@example.com', [{ id: topic['id'], subscription: 'opt_out' }])

segment = client.create_segment(
  name: 'Pro plan',
  filter: { type: 'rule', field: 'contact.properties.plan', operator: 'eq', value: 'pro' }
)
client.add_form_to_segment(segment['id'], form_id)

client.send_event(event: 'plan_upgraded', email: 'jane@example.com', payload: { plan: 'pro' })

broadcast = client.create_broadcast(
  segment_id: segment['id'], from: 'news@example.com', subject: 'What is new',
  html: '<p>Hi {{contact.first_name}}</p><p><a href="{{{unsubscribe_url}}}">Unsubscribe</a></p>'
)
audience = client.get_broadcast_audience(broadcast['id'])
client.send_broadcast(broadcast['id'], scheduled_at: 'in 2 hours',
                                       expected_recipients_count: audience['recipients_count'])
client.get_broadcast_metrics(broadcast_id: broadcast['id'])

import = client.upload_contact_import(File.open('contacts.csv'),
                                      column_map: { email: 'Email' }, on_conflict: 'upsert')
client.get_contact_import(import['id'])['status']

export = client.create_export(type: 'contacts', segment_id: segment['id'])
client.get_export(export['id'])['download_url']

client.add_suppressions(['bounced@example.com'])
client.list_audit_log(action: 'broadcast.scheduled', limit: 50)

client.delete_contact('jane@example.com') # => {"object"=>"contact", "id"=>"...", "deleted"=>true}
```

### Marketing Errors

Marketing resources answer errors as `{"statusCode", "name", "message"}`. Failures raise a subclass of `PauboxRails::Marketing::Error` chosen by status, carrying `status_code`, `name` and `response_body`, with the service's message as the exception message. Switch on `name`; the message is for people and can change.

Templates, template folders and suppressions answer an auth failure (a bad key or an inactive account) in the Email API's older format instead:

```json
{"errors": [{"code": 401, "title": "Invalid Access Token", "details": "Access token is missing or does not match endpoint username"}]}
```

For that format `name` is the first error's `title` and the message its `details`. Any other body (an HTML or empty error page) gives `name` `nil` and the message `Paubox Email API request failed (status <code>)`; the raw body stays on `response_body`.

| Status | Class | `name` |
|---|---|---|
| 400, 422 | `BadRequestError` | `validation_error` |
| 401 | `UnauthorizedError` | `missing_api_key`, or `Invalid Access Token` on templates, template folders and suppressions |
| 403 | `ForbiddenError` | `invalid_api_key`, `forbidden` |
| 404 | `NotFoundError` | `not_found` |
| 409, 429, 5xx | `Error` | `conflict`, `rate_limit_exceeded`, `internal_server_error`, `service_unavailable` |
| no API key | `MissingApiKeyError` | |

```ruby
begin
  client.create_contact(email: 'jane@example.com')
rescue PauboxRails::Marketing::Error => e
  e.status_code # 409
  e.name        # "conflict"
  e.message     # "a contact with this email already exists"
end
```

---

## Webhooks API

**Base URL:** `https://api.paubox.com/v1/webhooks`

Every request carries the `/endpoints` resource. The bare base is unrouted on the public gateway by design: the rule is scoped to `/endpoints` so the producers' event-ingest route stays private. Unlike Forms, the base is overridable with `base_url:` or `PAUBOX_WEBHOOKS_URL`.

### Authentication

An API key scoped for the events you want, sent as a Bearer header:

```
Authorization: Bearer <SCOPED_API_KEY>
```

Read from `PAUBOX_WEBHOOKS_API_KEY` when not passed explicitly. Calling a method without a key raises `MissingApiKeyError` before any request is sent. Which events a key may subscribe to follows from its scopes; the gem does not inspect them, so an event the key is not scoped for returns 403 and an unrecognised one 422.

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

```ruby
client = PauboxRails::Webhooks.client(api_key: ENV['PAUBOX_WEBHOOKS_API_KEY'])
```

---

### List Webhook Endpoints

**GET** `/endpoints`

Returns the endpoints this key can act on. Endpoints carrying an event the key is not scoped for are filtered out by the service.

**Query parameters:**
- `page` (integer, optional) — 1-based page number
- `items` (integer, optional) — page size

**Response (200):**
```json
{
  "data": [
    {
      "id": "2ec66c21-bf48-48eb-8d28-f80b2d6b77c7",
      "target_url": "https://example.com/paubox-webhook",
      "status": "active",
      "events": ["forms.submission.created"],
      "created_at": "2026-10-09T01:43:41.639968+00:00",
      "updated_at": "2026-10-09T01:43:41.639968+00:00"
    }
  ],
  "page_info": { "count": 1, "items": 50 }
}
```

`page_info.count` is the total number of matching endpoints, not the length of `data`.

```ruby
result = client.list_webhook_endpoints
result = client.list_webhook_endpoints(page: 2, items: 25)
```

Returns the full document — `data` plus `page_info` — since a caller paginating needs both.

---

### Create Webhook Endpoint

**POST** `/endpoints`

**Request body:**
- `target_url` (string, required) — an https URL resolving to a publicly routable address
- `events` (array of strings, required, non-empty)

**Response (201):**
```json
{
  "data": {
    "id": "2ec66c21-bf48-48eb-8d28-f80b2d6b77c7",
    "target_url": "https://example.com/paubox-webhook",
    "status": "active",
    "events": ["forms.submission.created"],
    "created_at": "2026-10-09T01:43:41.639968+00:00",
    "updated_at": "2026-10-09T01:43:41.639968+00:00",
    "signing_secret": "whsec_..."
  },
  "message": "Store this signing_secret now — it is not shown again."
}
```

`signing_secret` is returned only here. It is absent from get and list, and cannot be read back: recovering from a lost secret means replacing the endpoint.

**Errors:**
- `422` (`BadRequestError`) — missing or malformed `target_url`, an empty `events`, an unrecognised event, or a `target_url` that already has an endpoint
- `403` (`ForbiddenError`) — an event this key is not scoped for

```ruby
endpoint = client.create_webhook_endpoint(
  target_url: 'https://example.com/paubox-webhook',
  events: ['forms.submission.created']
)
endpoint['signing_secret']
```

Returns the endpoint itself, unwrapped from the `data` envelope.

---

### Get Webhook Endpoint

**GET** `/endpoints/<id>`

**Path parameter:**
- `endpoint_id` (UUID, required)

**Response (200):** the endpoint, wrapped in `data`. The signing secret is not included.

**Errors:**
- `404` (`NotFoundError`) — no such endpoint, or it belongs to another account

```ruby
client.get_webhook_endpoint('2ec66c21-bf48-48eb-8d28-f80b2d6b77c7')
```

An id that is not UUID-shaped raises `ArgumentError` before any request is sent.

---

### Update Webhook Endpoint

**PATCH** `/endpoints/<id>`

A partial update: only the fields sent are changed.

**Request body (all optional, at least one required):**
- `target_url` (string)
- `status` (string) — `"active"` or `"disabled"`
- `events` (array of strings) — replaces the list rather than adding to it

**Response (200):** the updated endpoint, wrapped in `data`.

```ruby
client.update_webhook_endpoint(endpoint_id, status: 'disabled')
client.update_webhook_endpoint(endpoint_id, target_url: 'https://example.com/new-hook')
```

`disabled` pauses deliveries without losing the subscription; `active` resumes them.

---

### Delete Webhook Endpoint

**DELETE** `/endpoints/<id>`

**Response:**
- `204` — deleted, no body
- `404` (`NotFoundError`) — no such endpoint, or it belongs to another account

Deleting stops every event on that endpoint and discards its signing secret.

```ruby
client.delete_webhook_endpoint(endpoint_id) # => true
```

---

### Webhook Errors

Failures raise a subclass of `PauboxRails::Webhooks::Error`, chosen by status:

| Status | Class |
|---|---|
| 400, 422 | `BadRequestError` |
| 401 | `UnauthorizedError` |
| 403 | `ForbiddenError` |
| 404 | `NotFoundError` |
| no API key | `MissingApiKeyError` |

The message is unwrapped from the service's `{"message": "..."}` shape rather than interpolating the raw body, so a caller sees `target_url: must be an https URL` instead of a JSON blob. An unexpected shape falls back to the raw body so nothing is lost.
