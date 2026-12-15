require 'erb'
require 'net/http'
require 'json'
require 'uri'

module PauboxRails
  module Marketing
    class Client
      DEFAULT_OPEN_TIMEOUT = 10
      DEFAULT_READ_TIMEOUT = 30

      attr_reader :api_key, :base_url

      def initialize(api_key: nil, base_url: nil)
        @api_key = api_key || (Paubox.configuration && Paubox.configuration.api_key)
        @base_url = (base_url || BASE_URL).sub(%r{/+\z}, '')
      end

      def list_contacts(params = {})
        authenticated_get('/contacts', params)
      end

      def create_contact(attrs)
        authenticated_post('/contacts', body: attrs)
      end

      def get_contact(contact)
        authenticated_get("/contacts/#{path_segment!(contact, 'contact')}")
      end

      def update_contact(contact, attrs)
        authenticated_patch("/contacts/#{path_segment!(contact, 'contact')}", body: attrs)
      end

      def delete_contact(contact)
        authenticated_delete("/contacts/#{path_segment!(contact, 'contact')}")
      end

      def restore_contact(contact)
        authenticated_post("/contacts/#{path_segment!(contact, 'contact')}/restore")
      end

      def list_contact_segments(contact, params = {})
        authenticated_get("/contacts/#{path_segment!(contact, 'contact')}/segments", params)
      end

      def add_contact_to_segment(contact, segment_id)
        authenticated_post(
          "/contacts/#{path_segment!(contact, 'contact')}/segments/#{path_segment!(segment_id, 'segment_id')}"
        )
      end

      def remove_contact_from_segment(contact, segment_id)
        authenticated_delete(
          "/contacts/#{path_segment!(contact, 'contact')}/segments/#{path_segment!(segment_id, 'segment_id')}"
        )
      end

      def list_contact_topics(contact, params = {})
        authenticated_get("/contacts/#{path_segment!(contact, 'contact')}/topics", params)
      end

      def update_contact_topics(contact, topics)
        authenticated_patch("/contacts/#{path_segment!(contact, 'contact')}/topics", body: { topics: topics })
      end

      def list_contact_activity(contact, params = {})
        authenticated_get("/contacts/#{path_segment!(contact, 'contact')}/activity", params)
      end

      def get_contact_engagement(contact)
        authenticated_get("/contacts/#{path_segment!(contact, 'contact')}/engagement")
      end

      def list_contact_consent_history(contact, params = {})
        authenticated_get("/contacts/#{path_segment!(contact, 'contact')}/consent-history", params)
      end

      def list_contact_properties(params = {})
        authenticated_get('/contact-properties', params)
      end

      def create_contact_property(attrs)
        authenticated_post('/contact-properties', body: attrs)
      end

      def get_contact_property(id)
        authenticated_get("/contact-properties/#{path_segment!(id, 'id')}")
      end

      def update_contact_property(id, attrs)
        authenticated_patch("/contact-properties/#{path_segment!(id, 'id')}", body: attrs)
      end

      def delete_contact_property(id)
        authenticated_delete("/contact-properties/#{path_segment!(id, 'id')}")
      end

      def list_contact_imports(params = {})
        authenticated_get('/contacts/imports', params)
      end

      def create_contact_import(attrs)
        authenticated_post('/contacts/imports', body: attrs)
      end

      def upload_contact_import(file, params = {})
        require_api_key!
        uri = URI.parse("#{@base_url}/contacts/imports")
        request = Net::HTTP::Post.new(uri.request_uri, auth_headers)
        fields = params.map do |key, value|
          [key.to_s, value.is_a?(Hash) || value.is_a?(Array) ? value.to_json : value.to_s]
        end
        filename = File.basename(file.respond_to?(:path) && file.path ? file.path : 'contacts.csv')
        request.set_form([['file', file, { filename: filename }]] + fields, 'multipart/form-data')
        handle_response(build_http(uri).request(request))
      end

      def get_contact_import(id)
        authenticated_get("/contacts/imports/#{path_segment!(id, 'id')}")
      end

      def preview_contact_import(id)
        authenticated_get("/contacts/imports/#{path_segment!(id, 'id')}/preview")
      end

      def start_contact_import(id, attrs)
        authenticated_post("/contacts/imports/#{path_segment!(id, 'id')}/start", body: attrs)
      end

      def list_segments(params = {})
        authenticated_get('/segments', params)
      end

      def create_segment(attrs)
        authenticated_post('/segments', body: attrs)
      end

      def preview_segment(attrs)
        authenticated_post('/segments/preview', body: attrs)
      end

      def get_segment_metrics(params = {})
        authenticated_get('/segments/metrics', params)
      end

      def get_segment(id)
        authenticated_get("/segments/#{path_segment!(id, 'id')}")
      end

      def update_segment(id, attrs)
        authenticated_patch("/segments/#{path_segment!(id, 'id')}", body: attrs)
      end

      def delete_segment(id)
        authenticated_delete("/segments/#{path_segment!(id, 'id')}")
      end

      def list_segment_contacts(id, params = {})
        authenticated_get("/segments/#{path_segment!(id, 'id')}/contacts", params)
      end

      def add_form_to_segment(id, form_id)
        authenticated_post("/segments/#{path_segment!(id, 'id')}/forms", body: { form_id: form_id })
      end

      def remove_form_from_segment(id, form_id)
        authenticated_delete("/segments/#{path_segment!(id, 'id')}/forms/#{path_segment!(form_id, 'form_id')}")
      end

      def list_topics(params = {})
        authenticated_get('/topics', params)
      end

      def create_topic(attrs)
        authenticated_post('/topics', body: attrs)
      end

      def get_topic(id)
        authenticated_get("/topics/#{path_segment!(id, 'id')}")
      end

      def update_topic(id, attrs)
        authenticated_patch("/topics/#{path_segment!(id, 'id')}", body: attrs)
      end

      def delete_topic(id)
        authenticated_delete("/topics/#{path_segment!(id, 'id')}")
      end

      def list_events(params = {})
        authenticated_get('/events', params)
      end

      def create_event(attrs)
        authenticated_post('/events', body: attrs)
      end

      def send_event(attrs)
        authenticated_post('/events/send', body: attrs)
      end

      def get_event(event)
        authenticated_get("/events/#{path_segment!(event, 'event')}")
      end

      def update_event(event, attrs)
        authenticated_patch("/events/#{path_segment!(event, 'event')}", body: attrs)
      end

      def delete_event(event)
        authenticated_delete("/events/#{path_segment!(event, 'event')}")
      end

      def list_broadcasts(params = {})
        authenticated_get('/broadcasts', params)
      end

      def create_broadcast(attrs)
        authenticated_post('/broadcasts', body: attrs)
      end

      def get_broadcast_metrics(params = {})
        authenticated_get('/broadcasts/metrics', params)
      end

      def get_broadcast(id)
        authenticated_get("/broadcasts/#{path_segment!(id, 'id')}")
      end

      def update_broadcast(id, attrs)
        authenticated_patch("/broadcasts/#{path_segment!(id, 'id')}", body: attrs)
      end

      def delete_broadcast(id)
        authenticated_delete("/broadcasts/#{path_segment!(id, 'id')}")
      end

      def duplicate_broadcast(id)
        authenticated_post("/broadcasts/#{path_segment!(id, 'id')}/duplicate")
      end

      def get_broadcast_audience(id)
        authenticated_get("/broadcasts/#{path_segment!(id, 'id')}/audience")
      end

      def preview_broadcast(id, attrs = {})
        authenticated_post("/broadcasts/#{path_segment!(id, 'id')}/preview", body: attrs)
      end

      def test_broadcast(id, attrs)
        authenticated_post("/broadcasts/#{path_segment!(id, 'id')}/test", body: attrs)
      end

      def send_broadcast(id, attrs = {})
        authenticated_post("/broadcasts/#{path_segment!(id, 'id')}/send", body: attrs)
      end

      def cancel_broadcast(id)
        authenticated_post("/broadcasts/#{path_segment!(id, 'id')}/cancel")
      end

      def list_broadcast_recipients(id, type, params = {})
        raise ArgumentError, 'type is required' if type.nil? || type.to_s.empty?

        authenticated_get("/broadcasts/#{path_segment!(id, 'id')}/recipients", (params || {}).merge(type: type))
      end

      def list_broadcast_clicked_links(id, params = {})
        authenticated_get("/broadcasts/#{path_segment!(id, 'id')}/clicked-links", params)
      end

      def list_automations(params = {})
        authenticated_get('/automations', params)
      end

      def create_automation(attrs)
        authenticated_post('/automations', body: attrs)
      end

      def get_automation_metrics(params = {})
        authenticated_get('/automations/metrics', params)
      end

      def get_automation(id)
        authenticated_get("/automations/#{path_segment!(id, 'id')}")
      end

      def update_automation(id, attrs)
        authenticated_patch("/automations/#{path_segment!(id, 'id')}", body: attrs)
      end

      def delete_automation(id)
        authenticated_delete("/automations/#{path_segment!(id, 'id')}")
      end

      def duplicate_automation(id)
        authenticated_post("/automations/#{path_segment!(id, 'id')}/duplicate")
      end

      def stop_automation(id, attrs = {})
        authenticated_post("/automations/#{path_segment!(id, 'id')}/stop", body: attrs)
      end

      def list_automation_runs(id, params = {})
        authenticated_get("/automations/#{path_segment!(id, 'id')}/runs", params)
      end

      def get_automation_run(id, run_id)
        authenticated_get("/automations/#{path_segment!(id, 'id')}/runs/#{path_segment!(run_id, 'run_id')}")
      end

      def list_exports(params = {})
        authenticated_get('/exports', params)
      end

      def create_export(attrs)
        authenticated_post('/exports', body: attrs)
      end

      def get_export(id)
        authenticated_get("/exports/#{path_segment!(id, 'id')}")
      end

      def list_audit_log(params = {})
        authenticated_get('/audit-log', params)
      end

      def get_settings
        authenticated_get('/settings')
      end

      def update_settings(attrs)
        authenticated_patch('/settings', body: attrs)
      end

      def list_templates(params = {})
        authenticated_get('/templates', params)
      end

      def create_template(attrs)
        authenticated_post('/templates', body: attrs)
      end

      def get_template(template)
        authenticated_get("/templates/#{path_segment!(template, 'template')}")
      end

      def update_template(template, attrs)
        authenticated_patch("/templates/#{path_segment!(template, 'template')}", body: attrs)
      end

      def delete_template(template)
        authenticated_delete("/templates/#{path_segment!(template, 'template')}")
      end

      def publish_template(template)
        authenticated_post("/templates/#{path_segment!(template, 'template')}/publish")
      end

      def duplicate_template(template)
        authenticated_post("/templates/#{path_segment!(template, 'template')}/duplicate")
      end

      def render_template(template, attrs = {})
        authenticated_post("/templates/#{path_segment!(template, 'template')}/render", body: attrs)
      end

      def revert_template(template, version_id)
        authenticated_post("/templates/#{path_segment!(template, 'template')}/revert",
                           body: { version_id: version_id })
      end

      def list_template_versions(template, params = {})
        authenticated_get("/templates/#{path_segment!(template, 'template')}/versions", params)
      end

      def get_template_version(template, version_id)
        authenticated_get(
          "/templates/#{path_segment!(template, 'template')}/versions/#{path_segment!(version_id, 'version_id')}"
        )
      end

      def list_template_folders(params = {})
        authenticated_get('/template-folders', params)
      end

      def create_template_folder(attrs)
        authenticated_post('/template-folders', body: attrs)
      end

      def get_template_folder(id)
        authenticated_get("/template-folders/#{path_segment!(id, 'id')}")
      end

      def update_template_folder(id, attrs)
        authenticated_patch("/template-folders/#{path_segment!(id, 'id')}", body: attrs)
      end

      def delete_template_folder(id)
        authenticated_delete("/template-folders/#{path_segment!(id, 'id')}")
      end

      def list_suppressions(params = {})
        authenticated_get('/suppressions', params)
      end

      def create_suppression(attrs)
        authenticated_post('/suppressions', body: attrs)
      end

      def get_suppression(suppression)
        authenticated_get("/suppressions/#{path_segment!(suppression, 'suppression')}")
      end

      def delete_suppression(suppression)
        authenticated_delete("/suppressions/#{path_segment!(suppression, 'suppression')}")
      end

      def add_suppressions(emails)
        authenticated_post('/suppressions/batch/add', body: { emails: emails })
      end

      def remove_suppressions(emails: nil, ids: nil)
        raise ArgumentError, 'pass exactly one of emails: or ids:' if emails.nil? == ids.nil?

        authenticated_post('/suppressions/batch/remove', body: emails.nil? ? { ids: ids } : { emails: emails })
      end

      private

      def path_segment!(value, name)
        raise ArgumentError, "#{name} is required and must not be empty" if value.nil? || value.to_s.empty?

        s = value.to_s
        raise ArgumentError, "#{name} must not be #{s.inspect}, which is not a valid id" if s == '.' || s == '..'

        ERB::Util.url_encode(s)
      end

      def authenticated_get(path, params = {})
        require_api_key!
        uri = URI.parse("#{@base_url}#{path}#{build_query(params)}")
        request = Net::HTTP::Get.new(uri.request_uri, auth_headers)
        handle_response(build_http(uri).request(request))
      end

      def authenticated_post(path, body: nil)
        require_api_key!
        uri = URI.parse("#{@base_url}#{path}")
        headers = body ? auth_headers('Content-Type' => 'application/json') : auth_headers
        request = Net::HTTP::Post.new(uri.request_uri, headers)
        request.body = body.to_json if body
        handle_response(build_http(uri).request(request))
      end

      def authenticated_patch(path, body: nil)
        require_api_key!
        uri = URI.parse("#{@base_url}#{path}")
        request = Net::HTTP::Patch.new(uri.request_uri, auth_headers('Content-Type' => 'application/json'))
        request.body = body.to_json if body
        handle_response(build_http(uri).request(request))
      end

      def authenticated_delete(path)
        require_api_key!
        uri = URI.parse("#{@base_url}#{path}")
        request = Net::HTTP::Delete.new(uri.request_uri, auth_headers)
        handle_response(build_http(uri).request(request))
      end

      def auth_headers(extra = {})
        { 'Authorization' => "Token token=#{@api_key}", 'Accept' => 'application/json' }.merge(extra)
      end

      def require_api_key!
        return if @api_key && !@api_key.to_s.empty?

        raise MissingApiKeyError, 'This endpoint requires the Email API key. Pass api_key: to ' \
                                  'PauboxRails::Marketing.client or set it with Paubox.configure.'
      end

      def build_query(params)
        filtered = (params || {}).each_with_object({}) do |(key, value), memo|
          next if value.nil?

          memo[key] = value.is_a?(Array) ? value.join(',') : value
        end
        return '' if filtered.empty?

        "?#{URI.encode_www_form(filtered)}"
      end

      def build_http(uri)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == 'https'
        http.open_timeout = DEFAULT_OPEN_TIMEOUT
        http.read_timeout = DEFAULT_READ_TIMEOUT
        http
      end

      def handle_response(response)
        code = response.code.to_i
        case code
        when 200..299
          response.body.to_s.empty? ? nil : JSON.parse(response.body)
        else
          body = error_body(response)
          legacy = body['errors'].is_a?(Array) && body['errors'].first.is_a?(Hash) ? body['errors'].first : {}
          message = [body['message'], legacy['details'], legacy['title']].find { |m| m.is_a?(String) && !m.empty? }
          raise error_class(code).new(
            message || "Paubox Email API request failed (status #{code})",
            status_code: code, name: body['name'] || legacy['title'], response_body: response.body
          )
        end
      end

      def error_class(code)
        case code
        when 400, 422 then BadRequestError
        when 401 then UnauthorizedError
        when 403 then ForbiddenError
        when 404 then NotFoundError
        else Error
        end
      end

      def error_body(response)
        parsed = JSON.parse(response.body.to_s)
        parsed.is_a?(Hash) ? parsed : {}
      rescue JSON::ParserError
        {}
      end
    end
  end
end
