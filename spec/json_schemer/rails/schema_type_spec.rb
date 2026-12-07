# frozen_string_literal: true

RSpec.describe JSONSchemer::Rails::SchemaType do
  let(:document) do
    JSONSchemer.openapi(
      {
        "openapi" => "3.1.0",
        "info" => { "title" => "Test", "version" => "1.0.0" },
        "paths" => {},
        "components" => {
          "schemas" => {
            "Id" => { "type" => "integer" },
            "IdAlias" => { "$ref" => "#/components/schemas/Id" },
            "IdAliasAlias" => { "$ref" => "#/components/schemas/IdAlias" },
            "Nullable" => { "type" => %w[string null] },
            "Untyped" => { "minLength" => 1 },
            "LoopA" => { "$ref" => "#/components/schemas/LoopB" },
            "LoopB" => { "$ref" => "#/components/schemas/LoopA" }
          }
        }
      }
    )
  end

  def schema(name)
    document.ref("#/components/schemas/#{name}")
  end

  describe ".declared" do
    it "returns the type declared directly on the schema" do
      expect(described_class.declared(schema("Id"))).to eq "integer"
    end

    it "follows a chain of $refs" do
      expect(described_class.declared(schema("IdAliasAlias"))).to eq "integer"
    end

    it "returns nil when no schema in the chain declares a type" do
      expect(described_class.declared(schema("Untyped"))).to be_nil
    end

    it "returns nil for circular $refs instead of looping" do
      expect(described_class.declared(schema("LoopA"))).to be_nil
    end
  end

  describe ".type?" do
    it "is true when the declared type matches" do
      expect(described_class.type?(schema("IdAlias"), "integer")).to be true
    end

    it "is true when the declared types include the type" do
      expect(described_class.type?(schema("Nullable"), "string")).to be true
    end

    it "is false when the declared type differs" do
      expect(described_class.type?(schema("IdAlias"), "boolean")).to be false
    end

    it "is false when no type is declared" do
      expect(described_class.type?(schema("Untyped"), "integer")).to be false
    end
  end
end
