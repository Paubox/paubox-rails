require 'paubox_rails/marketing/client'

module PauboxRails
  module Marketing
    BASE_URL = 'https://api.paubox.com/v1/email'.freeze

    class Error < StandardError
      attr_reader :status_code, :name, :response_body

      def initialize(message = nil, status_code: nil, name: nil, response_body: nil)
        super(message)
        @status_code = status_code
        @name = name
        @response_body = response_body
      end
    end
    class NotFoundError < Error; end
    class BadRequestError < Error; end
    class UnauthorizedError < Error; end
    class ForbiddenError < Error; end
    class MissingApiKeyError < Error; end

    def self.client(**options)
      Client.new(**options)
    end
  end
end
