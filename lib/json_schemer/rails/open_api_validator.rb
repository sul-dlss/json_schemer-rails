# frozen_string_literal: true

require "cgi"
require "yaml"

module JSONSchemer
  module Rails
    # This validates a request against the OpenAPI specification
    class OpenApiValidator
      def initialize(request, open_api_filename: "openapi.yml", ref_resolver: nil)
        @request = request
        @open_api_filename = open_api_filename
        @ref_resolver = ref_resolver
      end

      attr_reader :request, :ref_resolver

      def validate_body
        return unless should_validate_body?

        unless request.content_type == "application/json"
          raise RequestValidationError,
                '"Content-Type" request header must be set to "application/json".'
        end

        document.ref("#{request_openapi_path}/requestBody/content/application~1json/schema")
                .validate(JSON.parse(request.body.read))
      end

      # cast any parameters that are not part of the OpenAPI specification
      def validated_params
        parameter_specs.each do |spec|
          case spec["in"]
          when "query"
            validate_query_param(spec)
          when "path"
            validate_path_param(spec)
          end
        end
      end

      private

      # @return [Array<Hash>] An array of parameter specifications from the OpenAPI document.
      # @raises RequestValidationError if the OpenAPI specification cannot be found.
      def parameter_specs
        document.ref(request_openapi_path).value["parameters"] || []
      rescue JSONSchemer::InvalidRefPointer
        raise RequestValidationError, "Unable to find OpenAPI specification for #{request_openapi_path}"
      end

      def should_validate_body?
        return false if %w[delete get].include?(request.method.downcase) # no body to verify

        begin
          document.ref("#{request_openapi_path}/requestBody")
        rescue JSONSchemer::InvalidRefPointer
          # This schema doesn't specify a request body, so don't validate it
          return false
        end

        true
      end

      def document
        @document ||= JSONSchemer.openapi(open_api_struct, **options)
      end

      def options
        { ref_resolver: }.compact
      end

      def open_api_struct
        @open_api_struct ||= load_openapi_file
      end

      def load_openapi_file
        YAML.load_file(open_api_filename)
      end

      attr_reader :open_api_filename

      def open_api_filename=(val)
        @open_api_struct = nil
        @document = nil
        @open_api_filename = val
      end

      def validate_query_param(spec)
        result = request.query_parameters[spec["name"]]
        return unless result

        request.params[spec["name"]] &&= if SchemaType.type?(parameter_schema(spec), "boolean")
                                           ActiveModel::Type::Boolean.new.cast(result)
                                         else
                                           result
                                         end
      end

      def validate_path_param(spec) # rubocop:disable Metrics/AbcSize
        result = request.path_parameters[spec["name"].to_sym]
        validator = parameter_schema(spec)

        begin
          result = Integer(result) if SchemaType.type?(validator, "integer")
        rescue ArgumentError
          raise RequestValidationError, "#{result} is not an integer"
        end

        errors = validator.validate(result).to_a

        raise RequestValidationError, errors.join(", ") unless errors.empty?

        request.params[spec["name"]] = result
      end

      # @return [JSONSchemer::Schema] the schema for a parameter, resolving a top-level $ref
      #   against the OpenAPI document (and the ref_resolver, for remote refs)
      def parameter_schema(spec)
        ref = spec.dig("schema", "$ref")
        ref ? document.ref(ref) : JSONSchemer.schema(spec["schema"] || {})
      end

      def request_openapi_path
        verb = request.method.downcase
        path = json_ref_for_path
        "#/paths/#{path}/#{verb}"
      end

      def json_ref_for_path
        params = request.path_parameters.except(:controller, :action, :format)
        path = CGI.unescape(request.path).tr(" ", "+")
        params.each_key do |parameter|
          next unless path.match?(%r{/#{Regexp.escape(params[parameter])}(/|$)})

          path.sub!("/#{params[parameter]}", "/%7B#{parameter}%7D")
        end
        path.gsub("/", "~1")
      end
    end
  end
end
