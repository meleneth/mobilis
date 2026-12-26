# frozen_string_literal: true

require "prism"
require "spec_helper"

RSpec.describe "specialization boundary" do
  # The DSL is a composition boundary, and the manifest installs its
  # unconditional infrastructure plugins. All execution paths remain generic.
  def assembly_reference?(path, node, ancestors)
    method = ancestors.reverse.find { |ancestor| ancestor.is_a?(Prism::DefNode) }
    parent = ancestors.last
    if path == "lib/mobilis/dsl.rb"
      return false unless method && !%i[connect route named initialize add_http_service build generate deploy_kubernetes].include?(method.name)

      direct_constructor = parent.is_a?(Prism::CallNode) && parent.name == :new && parent.receiver.equal?(node)
      http_constructor = parent.is_a?(Prism::ArgumentsNode) && parent.arguments.first.equal?(node) &&
        ancestors[-2].is_a?(Prism::CallNode) && ancestors[-2].name == :add_http_service
      return node.slice.start_with?("Mobilis::Node::") && (direct_constructor || http_constructor)
    end
    path == "lib/mobilis/manifest.rb" && method&.name == :setup_plugins &&
      parent.is_a?(Prism::CallNode) && parent.name == :new && parent.receiver.equal?(node) &&
      %w[Mobilis::Plugin::WriteScripts Mobilis::Plugin::Plugerator Mobilis::Plugin::RunCommands
        Mobilis::Plugin::EnvVars Mobilis::Plugin::FilteredActiveResource].include?(node.slice)
  end

  def specialization_names
    @specialization_names ||= [Mobilis::Node, Mobilis::Realized, Mobilis::ServiceWriter, Mobilis::Plugin]
      .flat_map { |namespace| namespace.constants(false) }
      .map(&:to_s).uniq
  end

  def violations(source, path)
    parsed = Prism.parse(source)
    raise ArgumentError, "Cannot parse #{path}: #{parsed.errors.map(&:message).join(', ')}" unless parsed.success?

    findings = []
    visit = lambda do |node, ancestors|
      value = case node
      when Prism::ConstantPathNode then node.slice.gsub(/\s+/, "")
      when Prism::ConstantReadNode then node.name.to_s
      when Prism::StringNode, Prism::SymbolNode then node.unescaped
      end
      # Generic infrastructure may reference Base::Node/RealizedNode, but
      # not service-specific classes (including relative constant paths).
      qualified_specialization = value&.match?(/\A(?:::)?(?:Mobilis::)?(?:Node|Realized|ServiceWriter|Plugin)::[A-Z]|\A(?:::)?(?:Mobilis::)?Model::Rails::[A-Z]/)
      bare_specialization = node.is_a?(Prism::ConstantReadNode) && specialization_names.include?(value)
      declaration = ancestors.last.is_a?(Prism::ClassNode) && ancestors.last.constant_path.equal?(node)
      if (qualified_specialization || bare_specialization) && !declaration
        catalog_key = path == "lib/mobilis/browser/topology.rb" &&
          node.is_a?(Prism::StringNode) && ancestors.last.is_a?(Prism::AssocNode) &&
          ancestors.last.key.equal?(node) &&
          ancestors.any? { |ancestor| ancestor.is_a?(Prism::ConstantWriteNode) && ancestor.name == :TYPE_METADATA }
        unless catalog_key || assembly_reference?(path, node, ancestors)
          findings << "#{path}:#{node.location.start_line}: #{value}"
        end
      end
      node.compact_child_nodes.each { |child| visit.call(child, ancestors + [node]) }
    end
    visit.call(parsed.value, [])
    findings.uniq
  end

  it "keeps base classes, shared roles and orchestration independent of concrete services" do
    root = File.expand_path("../..", __dir__)
    paths = %w[
      lib/mobilis/*.rb
      lib/mobilis/base/**/*.rb
      lib/mobilis/compose/**/*.rb
      lib/mobilis/services/**/*.rb
      lib/mobilis/primitives/**/*.rb
      lib/mobilis/util/**/*.rb
      lib/mobilis/mixins/**/*.rb
      lib/mobilis/generation/**/*.rb
      lib/mobilis/kubernetes/**/*.rb
      lib/mobilis/browser/**/*.rb
      lib/mobilis/dsl.rb
      lib/mobilis/system.rb
      lib/mobilis/manifest.rb
      lib/mobilis/realized_env.rb
      lib/mobilis/realized/http_application.rb
    ].flat_map { |pattern| Dir.glob(pattern, base: root) }.uniq.sort
    expect(paths).to include("lib/mobilis/base/node.rb", "lib/mobilis/base/realized_node.rb")

    findings = paths.flat_map { |path| violations(File.read(File.join(root, path)), path) }
    expect(findings).to be_empty, findings.join("\n")
  end

  it "rejects conditionals, case dispatch, direct constants and string-based type dispatch" do
    source = <<~RUBY_SOURCE
      if provider.is_a?(Mobilis::Realized::Kafka)
        do_something
      end
      case provider
      when Node::GooglePubSub then something_else
      end
      Realized::Cassandra::PORT
      provider.class.name == "Mobilis::Realized::Kafka"
      provider.is_a?(Kafka)
    RUBY_SOURCE
    findings = violations(source, "lib/mobilis/base/realized_node.rb")
    expect(findings.map { |finding| finding.split(":")[1] }.uniq).to eq(%w[1 5 7 8 9])
  end

  it "allows generic structural tests and rejects specialization switches inside DSL methods" do
    generic = "provider.is_a?(Mobilis::Base::Node); each_node_of_type(klass)"
    expect(violations(generic, "lib/mobilis/base/node.rb")).to be_empty
    expect(violations("def kafka(name); Mobilis::Node::Kafka.new(name); end", "lib/mobilis/dsl.rb")).to be_empty
    expect(violations("def connect; Mobilis::Node::Kafka.new(name); end", "lib/mobilis/dsl.rb")).not_to be_empty
    expect(violations("def connect; provider.is_a?(Mobilis::Node::Kafka); end", "lib/mobilis/dsl.rb")).not_to be_empty
  end

  it "realizes a new service and lets it configure an ordinary consumer without core changes" do
    config_class = Class.new(Mobilis::Base::Node) do
      def connect_from(consumer, force_skip_health_checks:, publish:, subscribe:)
        edge = super(consumer, force_skip_health_checks: force_skip_health_checks, publish: nil, subscribe: nil)
        edge[:extension_role] = publish
        edge
      end
    end
    realized_class = Class.new(Mobilis::Base::RealizedNode) do
      def configure_consumer(consumer, edge)
        consumer.add_compose_raw_var("NEW_SERVICE_ENDPOINT", "#{name}/#{edge.fetch(:extension_role)}")
      end
    end
    stub_const("ArchitectureProbeNode", config_class)
    config_class.realized_class = realized_class
    system = Mobilis::System.new("extension")
    subclass = Class.new(config_class)
    stub_const("ArchitectureProbeSubclass", subclass)
    provider = subclass.new("provider")
    consumer = Mobilis::Node::Redis.new("consumer")
    system << provider
    system << consumer
    Mobilis::DSL::DSLContext.new(system).connect(from: consumer, to: provider, publish: "events")

    manifest = Mobilis::Manifest.new(system, suppress_plugins: true)
    manifest.realized_envs.each do |env|
      expect(env.realized_node_by_name("provider")).to be_a(realized_class)
      expect(env.realized_node_by_name("consumer").compose.clean_shrunk[:environment]).to include("NEW_SERVICE_ENDPOINT=provider/events")
    end
  end
end
