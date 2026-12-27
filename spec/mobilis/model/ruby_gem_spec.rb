# frozen_string_literal: true

require "spec_helper"

RSpec.describe Mobilis::Model::RubyGem do
  it "declares a plain gem" do
    dependency = described_class.new("view_component")
    expect(GAST.build { |file| dependency.declare_in(file) }.to_source).to eq("gem \"view_component\"\n")
  end

  it "declares git, branch, require, and multiple groups as Gemfile intent" do
    dependency = described_class.new(
      "retroui-rails", git: "https://github.com/meleneth/retroui-rails.git",
      branch: "main", require_name: "retro_ui/rails", group: "development,test"
    )
    expected = 'gem "retroui-rails", git: "https://github.com/meleneth/retroui-rails.git", branch: "main", require: "retro_ui/rails", group: [:development, :test]'
    document = GAST.build { |file| dependency.declare_in(file) }
    expect(document.to_source).to eq(expected + "\n")
    expect(document.edit { |file| dependency.declare_in(file) }.to_source).to eq(document.to_source)
  end

  it "reconciles a path sourced gem without rewriting unrelated source" do
    dependency = described_class.new("mel-mnbme", path: "../localgems/mel-mnbme")
    document = GAST.parse("# keep\ngem 'mel-mnbme' # keep too\n")
    expect(document.edit { |file| dependency.declare_in(file) }.to_source).
      to eq("# keep\ngem 'mel-mnbme', path: \"../localgems/mel-mnbme\" # keep too\n")
  end

  it "round trips through a hash" do
    gem = described_class.new("redis", group: "development,test")

    expect(described_class.from_h(gem.to_h).to_h).to eq(gem.to_h)
  end
end
