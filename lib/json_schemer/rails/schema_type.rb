# frozen_string_literal: true

module JSONSchemer
  module Rails
    # Finds the "type" a schema declares, following any chain of $refs to get there
    # (e.g. a components/schemas entry that is only an alias for another schema,
    # possibly in a remote document resolved by the ref_resolver).
    module SchemaType
      # @param schema [JSONSchemer::Schema]
      # @param type [String] e.g. "integer" or "boolean"
      # @return [Boolean] true if the schema's declared type is (or includes) the given type
      def self.type?(schema, type)
        Array(declared(schema)).include?(type)
      end

      # @param schema [JSONSchemer::Schema]
      # @return [String, Array<String>, nil] nil if no schema in the chain declares a type
      def self.declared(schema)
        visited = Set.new
        while schema
          type = schema.parsed["type"]
          return type.value if type

          ref = schema.parsed["$ref"]
          return unless ref && visited.add?(ref.ref_uri.to_s)

          schema = ref.ref_schema
        end
      end
    end
  end
end
