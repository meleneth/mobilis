# frozen_string_literal: true

require "feral/cpp_project"
require "feral/sml"
require_relative "machines"

module CoelacanthProject
  SOURCES = %w[
    include/protocol.hpp include/runtime.hpp include/udp.hpp
    src/central_dispatch.cpp src/client.cpp src/heartbeat.cpp
    src/protocol.cpp src/readiness.cpp src/roomserver.cpp src/runtime.cpp
    src/udp.cpp src/worldserver.cpp
    tests/machines.cpp tests/protocol.cpp tests/udp.cpp
  ].freeze

  def self.build(files)
    missing = SOURCES - files.keys
    raise ArgumentError, "missing Coelacanth sources: #{missing.join(', ')}" unless missing.empty?
    Feral::CppProject.build("coelacanth") do
      dependency :sml
      dependency :catch2
      CoelacanthProject::SOURCES.each { |path| source path, files.fetch(path) }
      source "include/registration_machine.hpp", CoelacanthMachines.registration
      source "include/client_machine.hpp", CoelacanthMachines.client
      library :protocol, sources: %w[src/protocol.cpp src/runtime.cpp src/udp.cpp]
      executable :central_dispatch, sources: ["src/central_dispatch.cpp"], links: [:protocol]
      executable :worldserver, sources: ["src/worldserver.cpp"], links: [:protocol, "sml::sml"]
      executable :roomserver, sources: ["src/roomserver.cpp"], links: [:protocol, "sml::sml"]
      executable :heartbeat, sources: ["src/heartbeat.cpp"], links: [:protocol]
      executable :coelacanth, sources: ["src/client.cpp"], links: [:protocol, "sml::sml"]
      executable :readiness, sources: ["src/readiness.cpp"], links: [:protocol]
      executable :coelacanth_tests,
        sources: %w[tests/machines.cpp tests/protocol.cpp tests/udp.cpp],
        links: [:protocol, "sml::sml", "Catch2::Catch2WithMain"]
      test :coelacanth_tests, target: :coelacanth_tests
    end
  end

  def self.from_directory(root = __dir__)
    build(SOURCES.to_h { |path| [path, File.binread(File.join(root, path))] })
  end
end
