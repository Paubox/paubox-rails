require 'spec_helper'
require 'tempfile'

RSpec.describe PauboxRails::Marketing::Client do
  let(:api_key) { 'email-api-key' }
  let(:client) { described_class.new(api_key: api_key) }
  let(:id) { '0193b0c2-6f3e-7c4a-9d2e-5f1a2b3c4d5e' }
  let(:id2) { '0193b0c2-6f3e-7c4a-9d2e-5f1a2b3c4d5f' }
  let(:http) { instance_double(Net::HTTP) }

  before do
    allow(Net::HTTP).to receive(:new).and_return(http)
    allow(http).to receive(:use_ssl=)
    allow(http).to receive(:open_timeout=)
    allow(http).to receive(:read_timeout=)
  end

  def response_double(code, body)
    instance_double(Net::HTTPResponse, code: code, body: body)
  end

  def capture(code = '200', body = { 'object' => 'ok' }.to_json)
    captured = {}
    allow(http).to receive(:request) do |req|
      captured[:request] = req
      response_double(code, body)
    end
    captured
  end

  describe 'configuration' do
    it 'defaults to the Email API base URL' do
      expect(client.base_url).to eq('https://api.paubox.com/v1/email')
    end

    it 'accepts a base_url override and trims trailing slashes' do
      c = described_class.new(api_key: api_key, base_url: 'https://api.staging.paubox.net/v1/email/')
      expect(c.base_url).to eq('https://api.staging.paubox.net/v1/email')
    end

    it 'falls back to the key set with Paubox.configure' do
      Paubox.configure { |c| c.api_key = 'from-config' }
      expect(described_class.new.api_key).to eq('from-config')
    ensure
      Paubox.configure { |c| c.api_key = nil }
    end

    it 'is built by PauboxRails::Marketing.client' do
      expect(PauboxRails::Marketing.client(api_key: api_key)).to be_a(described_class)
    end

    it 'sends the Email API token header' do
      captured = capture
      client.list_topics
      expect(captured[:request]['Authorization']).to eq("Token token=#{api_key}")
      expect(captured[:request]['Accept']).to eq('application/json')
    end

    it 'raises MissingApiKeyError before any request when there is no key' do
      expect(Net::HTTP).not_to receive(:new)
      expect { described_class.new(api_key: nil).list_topics }
        .to raise_error(PauboxRails::Marketing::MissingApiKeyError, /Email API key/)
    end

    it 'rejects empty and dot identifiers before any request' do
      expect(Net::HTTP).not_to receive(:new)
      expect { client.get_contact(nil) }.to raise_error(ArgumentError, /contact is required/)
      expect { client.get_segment('..') }.to raise_error(ArgumentError, /not a valid id/)
      expect { client.remove_contact_from_segment(id, '..') }.to raise_error(ArgumentError, /not a valid id/)
      expect { client.remove_form_from_segment(id, '.') }.to raise_error(ArgumentError, /not a valid id/)
    end

    it 'requires type for broadcast recipients before any request' do
      expect(Net::HTTP).not_to receive(:new)
      expect { client.list_broadcast_recipients(id, nil) }.to raise_error(ArgumentError, /type is required/)
      expect { client.list_broadcast_recipients(id, '') }.to raise_error(ArgumentError, /type is required/)
    end
  end

  describe 'operations' do
    operations = [
      [:list_contacts, [], 'GET', '/contacts', nil],
      [:create_contact, [{ email: 'jane@example.com' }], 'POST', '/contacts', { email: 'jane@example.com' }],
      [:get_contact, [:id], 'GET', '/contacts/:id', nil],
      [:update_contact, [:id, { first_name: 'Jane' }], 'PATCH', '/contacts/:id', { first_name: 'Jane' }],
      [:delete_contact, [:id], 'DELETE', '/contacts/:id', nil],
      [:restore_contact, [:id], 'POST', '/contacts/:id/restore', nil],
      [:list_contact_segments, [:id], 'GET', '/contacts/:id/segments', nil],
      [:add_contact_to_segment, %i[id id2], 'POST', '/contacts/:id/segments/:id2', nil],
      [:remove_contact_from_segment, %i[id id2], 'DELETE', '/contacts/:id/segments/:id2', nil],
      [:list_contact_topics, [:id], 'GET', '/contacts/:id/topics', nil],
      [:update_contact_topics, [:id, [{ id: 't', subscription: 'opt_in' }]], 'PATCH', '/contacts/:id/topics',
       { topics: [{ id: 't', subscription: 'opt_in' }] }],
      [:list_contact_activity, [:id], 'GET', '/contacts/:id/activity', nil],
      [:get_contact_engagement, [:id], 'GET', '/contacts/:id/engagement', nil],
      [:list_contact_consent_history, [:id], 'GET', '/contacts/:id/consent-history', nil],

      [:list_contact_properties, [], 'GET', '/contact-properties', nil],
      [:create_contact_property, [{ key: 'plan', type: 'string' }], 'POST', '/contact-properties',
       { key: 'plan', type: 'string' }],
      [:get_contact_property, [:id], 'GET', '/contact-properties/:id', nil],
      [:update_contact_property, [:id, { label: 'Plan' }], 'PATCH', '/contact-properties/:id', { label: 'Plan' }],
      [:delete_contact_property, [:id], 'DELETE', '/contact-properties/:id', nil],

      [:list_contact_imports, [], 'GET', '/contacts/imports', nil],
      [:create_contact_import, [{ file_name: 'c.csv', content_type: 'text/csv', size_bytes: 10 }], 'POST',
       '/contacts/imports', { file_name: 'c.csv', content_type: 'text/csv', size_bytes: 10 }],
      [:get_contact_import, [:id], 'GET', '/contacts/imports/:id', nil],
      [:preview_contact_import, [:id], 'GET', '/contacts/imports/:id/preview', nil],
      [:start_contact_import, [:id, { column_map: { email: 'Email' } }], 'POST', '/contacts/imports/:id/start',
       { column_map: { email: 'Email' } }],

      [:list_segments, [], 'GET', '/segments', nil],
      [:create_segment, [{ name: 'Pro' }], 'POST', '/segments', { name: 'Pro' }],
      [:preview_segment, [{ filter: { type: 'and', rules: [] } }], 'POST', '/segments/preview',
       { filter: { type: 'and', rules: [] } }],
      [:get_segment_metrics, [], 'GET', '/segments/metrics', nil],
      [:get_segment, [:id], 'GET', '/segments/:id', nil],
      [:update_segment, [:id, { name: 'Renamed' }], 'PATCH', '/segments/:id', { name: 'Renamed' }],
      [:delete_segment, [:id], 'DELETE', '/segments/:id', nil],
      [:list_segment_contacts, [:id], 'GET', '/segments/:id/contacts', nil],
      [:add_form_to_segment, %i[id id2], 'POST', '/segments/:id/forms', { form_id: :id2 }],
      [:remove_form_from_segment, %i[id id2], 'DELETE', '/segments/:id/forms/:id2', nil],

      [:list_topics, [], 'GET', '/topics', nil],
      [:create_topic, [{ name: 'News', default_subscription: 'opt_in' }], 'POST', '/topics',
       { name: 'News', default_subscription: 'opt_in' }],
      [:get_topic, [:id], 'GET', '/topics/:id', nil],
      [:update_topic, [:id, { visibility: 'private' }], 'PATCH', '/topics/:id', { visibility: 'private' }],
      [:delete_topic, [:id], 'DELETE', '/topics/:id', nil],

      [:list_events, [], 'GET', '/events', nil],
      [:create_event, [{ name: 'plan_upgraded' }], 'POST', '/events', { name: 'plan_upgraded' }],
      [:send_event, [{ event: 'plan_upgraded', email: 'jane@example.com' }], 'POST', '/events/send',
       { event: 'plan_upgraded', email: 'jane@example.com' }],
      [:get_event, [:id], 'GET', '/events/:id', nil],
      [:update_event, [:id, { schema: nil }], 'PATCH', '/events/:id', { schema: nil }],
      [:delete_event, [:id], 'DELETE', '/events/:id', nil],

      [:list_broadcasts, [], 'GET', '/broadcasts', nil],
      [:create_broadcast, [{ segment_id: 's', from: 'a@example.com', subject: 'Hi' }], 'POST', '/broadcasts',
       { segment_id: 's', from: 'a@example.com', subject: 'Hi' }],
      [:get_broadcast_metrics, [], 'GET', '/broadcasts/metrics', nil],
      [:get_broadcast, [:id], 'GET', '/broadcasts/:id', nil],
      [:update_broadcast, [:id, { subject: 'New' }], 'PATCH', '/broadcasts/:id', { subject: 'New' }],
      [:delete_broadcast, [:id], 'DELETE', '/broadcasts/:id', nil],
      [:duplicate_broadcast, [:id], 'POST', '/broadcasts/:id/duplicate', nil],
      [:get_broadcast_audience, [:id], 'GET', '/broadcasts/:id/audience', nil],
      [:preview_broadcast, [:id], 'POST', '/broadcasts/:id/preview', {}],
      [:test_broadcast, [:id, { to: ['qa@example.com'] }], 'POST', '/broadcasts/:id/test', { to: ['qa@example.com'] }],
      [:send_broadcast, [:id, { expected_recipients_count: 5 }], 'POST', '/broadcasts/:id/send',
       { expected_recipients_count: 5 }],
      [:cancel_broadcast, [:id], 'POST', '/broadcasts/:id/cancel', nil],
      [:list_broadcast_recipients, [:id, 'opened'], 'GET', '/broadcasts/:id/recipients?type=opened', nil],
      [:list_broadcast_clicked_links, [:id], 'GET', '/broadcasts/:id/clicked-links', nil],

      [:list_automations, [], 'GET', '/automations', nil],
      [:create_automation, [{ name: 'Follow-up' }], 'POST', '/automations', { name: 'Follow-up' }],
      [:get_automation_metrics, [], 'GET', '/automations/metrics', nil],
      [:get_automation, [:id], 'GET', '/automations/:id', nil],
      [:update_automation, [:id, { status: 'enabled' }], 'PATCH', '/automations/:id', { status: 'enabled' }],
      [:delete_automation, [:id], 'DELETE', '/automations/:id', nil],
      [:duplicate_automation, [:id], 'POST', '/automations/:id/duplicate', nil],
      [:stop_automation, [:id, { cancel_runs: true }], 'POST', '/automations/:id/stop', { cancel_runs: true }],
      [:list_automation_runs, [:id], 'GET', '/automations/:id/runs', nil],
      [:get_automation_run, %i[id id2], 'GET', '/automations/:id/runs/:id2', nil],

      [:list_exports, [], 'GET', '/exports', nil],
      [:create_export, [{ type: 'contacts' }], 'POST', '/exports', { type: 'contacts' }],
      [:get_export, [:id], 'GET', '/exports/:id', nil],

      [:list_audit_log, [], 'GET', '/audit-log', nil],

      [:get_settings, [], 'GET', '/settings', nil],
      [:update_settings, [{ business: { company_name: 'Acme' } }], 'PATCH', '/settings',
       { business: { company_name: 'Acme' } }],

      [:list_templates, [], 'GET', '/templates', nil],
      [:create_template, [{ name: 'Welcome', html: '<p>Hi</p>' }], 'POST', '/templates',
       { name: 'Welcome', html: '<p>Hi</p>' }],
      [:get_template, [:id], 'GET', '/templates/:id', nil],
      [:update_template, [:id, { subject: 'Hi' }], 'PATCH', '/templates/:id', { subject: 'Hi' }],
      [:delete_template, [:id], 'DELETE', '/templates/:id', nil],
      [:publish_template, [:id], 'POST', '/templates/:id/publish', nil],
      [:duplicate_template, [:id], 'POST', '/templates/:id/duplicate', nil],
      [:render_template, [:id, { variables: { name: 'Jane' } }], 'POST', '/templates/:id/render',
       { variables: { name: 'Jane' } }],
      [:revert_template, %i[id id2], 'POST', '/templates/:id/revert', { version_id: :id2 }],
      [:list_template_versions, [:id], 'GET', '/templates/:id/versions', nil],
      [:get_template_version, %i[id id2], 'GET', '/templates/:id/versions/:id2', nil],

      [:list_template_folders, [], 'GET', '/template-folders', nil],
      [:create_template_folder, [{ name: 'Onboarding' }], 'POST', '/template-folders', { name: 'Onboarding' }],
      [:get_template_folder, [:id], 'GET', '/template-folders/:id', nil],
      [:update_template_folder, [:id, { name: 'Renamed' }], 'PATCH', '/template-folders/:id', { name: 'Renamed' }],
      [:delete_template_folder, [:id], 'DELETE', '/template-folders/:id', nil],

      [:list_suppressions, [], 'GET', '/suppressions', nil],
      [:create_suppression, [{ email: 'jane@example.com' }], 'POST', '/suppressions', { email: 'jane@example.com' }],
      [:get_suppression, [:id], 'GET', '/suppressions/:id', nil],
      [:delete_suppression, [:id], 'DELETE', '/suppressions/:id', nil],
      [:add_suppressions, [['a@example.com']], 'POST', '/suppressions/batch/add', { emails: ['a@example.com'] }],
      [:remove_suppressions, [{ ids: [:id] }], 'POST', '/suppressions/batch/remove', { ids: [:id] }]
    ]

    operations.each do |method_name, args, verb, route, body|
      it "##{method_name} sends #{verb} #{route}" do
        ids = { id: id, id2: id2 }
        resolve = lambda do |value|
          case value
          when Symbol then ids.fetch(value, value)
          when Array then value.map { |v| resolve.call(v) }
          when Hash then value.each_with_object({}) { |(k, v), m| m[k] = resolve.call(v) }
          else value
          end
        end
        captured = capture
        call_args = resolve.call(args)

        result = if method_name == :remove_suppressions
                   client.public_send(method_name, **call_args.last)
                 else
                   client.public_send(method_name, *call_args)
                 end

        request = captured[:request]
        expect(result).to eq('object' => 'ok')
        expect(request.method).to eq(verb)
        expect(request.path).to eq("/v1/email#{route.gsub(':id2', id2).gsub(':id', id)}")
        if body.nil?
          expect(request.body).to be_nil
        else
          expect(JSON.parse(request.body)).to eq(JSON.parse(resolve.call(body).to_json))
          expect(request['Content-Type']).to eq('application/json')
        end
      end
    end

    it 'covers every operation published at /v1/email' do
      expect(operations.size).to eq(97)
    end
  end

  describe 'responses' do
    it 'returns the create envelope on 201' do
      capture('201', { 'object' => 'contact', 'id' => id }.to_json)
      expect(client.create_contact(email: 'jane@example.com')).to eq('object' => 'contact', 'id' => id)
    end

    it 'returns the accepted body on 202' do
      capture('202', { 'object' => 'export', 'id' => id, 'status' => 'queued' }.to_json)
      expect(client.create_export(type: 'contacts')['status']).to eq('queued')
    end

    it 'returns the full object from creates on templates' do
      template = { 'object' => 'template', 'id' => id, 'name' => 'Welcome', 'status' => 'draft' }
      capture('201', template.to_json)
      expect(client.create_template(name: 'Welcome')).to eq(template)
    end

    it 'returns nil for an empty success body, as Paubox::MarketingClient does' do
      capture('204', '')
      expect(client.delete_contact(id)).to be_nil
    end

    it 'returns the delete envelope' do
      capture('200', { 'object' => 'contact', 'id' => id, 'deleted' => true }.to_json)
      result = client.delete_contact(id)
      expect(result['deleted']).to be(true)
      expect(result['id']).to eq(id)
    end

    it 'returns list documents with has_more and data' do
      capture('200', { 'object' => 'list', 'has_more' => true, 'data' => [{ 'id' => id }] }.to_json)
      result = client.list_topics
      expect(result['has_more']).to be(true)
      expect(result['data'].first['id']).to eq(id)
    end
  end

  describe 'paging and query parameters' do
    it 'sends limit and after, dropping nil values' do
      captured = capture
      client.list_contacts(limit: 100, after: id, before: nil)
      expect(captured[:request].path).to eq("/v1/email/contacts?limit=100&after=#{id}")
    end

    it 'sends before for the previous page' do
      captured = capture
      client.list_segment_contacts(id, before: id2)
      expect(captured[:request].path).to eq("/v1/email/segments/#{id}/contacts?before=#{id2}")
    end

    it 'joins array filters with commas' do
      captured = capture
      client.get_broadcast_metrics(metrics: %w[sent opened], broadcast_id: [id, id2])
      expect(captured[:request].path)
        .to eq("/v1/email/broadcasts/metrics?metrics=sent%2Copened&broadcast_id=#{id}%2C#{id2}")
    end

    it 'escapes a contact addressed by email' do
      captured = capture
      client.get_contact('jane+tag@example.com')
      expect(captured[:request].path).to eq('/v1/email/contacts/jane%2Btag%40example.com')
    end

    it 'keeps a slash in an identifier from changing the path' do
      captured = capture
      client.get_template('a/../../forms')
      expect(captured[:request].path).to eq('/v1/email/templates/a%2F..%2F..%2Fforms')
    end

    it 'encodes spaces in a path segment as %20' do
      captured = capture
      client.get_event('plan upgraded')
      expect(captured[:request].path).to eq('/v1/email/events/plan%20upgraded')
    end

    it 'sends type and paging for broadcast recipients' do
      captured = capture
      client.list_broadcast_recipients(id, 'clicked', limit: 10)
      expect(captured[:request].path).to eq("/v1/email/broadcasts/#{id}/recipients?limit=10&type=clicked")
    end
  end

  describe '#upload_contact_import' do
    it 'posts the file as multipart with JSON-encoded structured fields' do
      file = Tempfile.new(['contacts', '.csv'])
      file.write("Email\njane@example.com\n")
      file.rewind
      captured = capture('201', { 'object' => 'contact_import', 'id' => id }.to_json)

      result = client.upload_contact_import(file, column_map: { email: 'Email' }, on_conflict: 'upsert')

      request = captured[:request]
      expect(result['id']).to eq(id)
      expect(request.method).to eq('POST')
      expect(request.path).to eq('/v1/email/contacts/imports')
      expect(request['Authorization']).to eq("Token token=#{api_key}")
      expect(request['Content-Type']).to start_with('multipart/form-data')
    ensure
      file.close!
    end
  end

  describe '#remove_suppressions' do
    it 'requires exactly one of emails: or ids:' do
      expect { client.remove_suppressions }.to raise_error(ArgumentError, /exactly one/)
      expect { client.remove_suppressions(emails: ['a@example.com'], ids: [id]) }
        .to raise_error(ArgumentError, /exactly one/)
    end
  end

  describe 'errors' do
    def error_body(code, name, message)
      { 'statusCode' => code, 'name' => name, 'message' => message }.to_json
    end

    it 'maps 409 onto Marketing::Error, keeping name and status' do
      body = error_body(409, 'conflict', 'a contact with this email exists')
      capture('409', body)

      expect { client.create_contact(email: 'jane@example.com') }
        .to raise_error(PauboxRails::Marketing::Error) { |e|
          expect(e.status_code).to eq(409)
          expect(e.name).to eq('conflict')
          expect(e.message).to eq('a contact with this email exists')
          expect(e.response_body).to eq(body)
        }
    end

    {
      '422' => [PauboxRails::Marketing::BadRequestError, 'validation_error'],
      '401' => [PauboxRails::Marketing::UnauthorizedError, 'missing_api_key'],
      '403' => [PauboxRails::Marketing::ForbiddenError, 'invalid_api_key'],
      '404' => [PauboxRails::Marketing::NotFoundError, 'not_found'],
      '503' => [PauboxRails::Marketing::Error, 'service_unavailable']
    }.each do |code, (klass, name)|
      it "maps #{code} onto #{klass.name.split('::').last}" do
        capture(code, error_body(code.to_i, name, 'nope'))

        expect { client.get_topic(id) }.to raise_error(klass) { |e|
          expect(e.name).to eq(name)
          expect(e.status_code).to eq(code.to_i)
        }
      end
    end

    it 'maps the invalid key answer from a Marketing resource' do
      capture('403', '{"statusCode":403,"name":"invalid_api_key","message":"API key is invalid"}')

      expect { client.list_contacts }.to raise_error(PauboxRails::Marketing::ForbiddenError) { |e|
        expect(e.status_code).to eq(403)
        expect(e.name).to eq('invalid_api_key')
        expect(e.message).to eq('API key is invalid')
      }
    end

    it 'maps the errors-array answer from templates, template folders and suppressions' do
      body = '{"errors":[{"code":401,"details":"Access token is missing or does not match endpoint username",' \
             '"title":"Invalid Access Token"}]}'
      capture('401', body)

      %i[list_templates list_template_folders list_suppressions].each do |method_name|
        expect { client.public_send(method_name) }.to raise_error(PauboxRails::Marketing::UnauthorizedError) { |e|
          expect(e.status_code).to eq(401)
          expect(e.name).to eq('Invalid Access Token')
          expect(e.message).to eq('Access token is missing or does not match endpoint username')
          expect(e.response_body).to eq(body)
        }
      end
    end

    it 'falls back to a generic message when the body is not the envelope' do
      capture('502', '<html>bad gateway</html>')

      expect { client.list_topics }.to raise_error(PauboxRails::Marketing::Error) { |e|
        expect(e.name).to be_nil
        expect(e.message).to eq('Paubox Email API request failed (status 502)')
        expect(e.response_body).to eq('<html>bad gateway</html>')
      }
    end

    it 'falls back to a generic message for an empty 404' do
      capture('404', '')

      expect { client.list_topics }.to raise_error(PauboxRails::Marketing::NotFoundError) { |e|
        expect(e.name).to be_nil
        expect(e.message).to eq('Paubox Email API request failed (status 404)')
      }
    end
  end
end
