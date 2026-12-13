#!/usr/bin/env ruby
# frozen_string_literal: true

require "mobilis"
require "feral/cpp_project"
require "feral/sml"

payload = Mobilis::EmbeddedArchive.pack(files: {
  "include/protocol.hpp" => File.binread(File.join(__dir__, "include/protocol.hpp")),
  "include/runtime.hpp" => File.binread(File.join(__dir__, "include/runtime.hpp")),
  "include/udp.hpp" => File.binread(File.join(__dir__, "include/udp.hpp")),
  "src/central_dispatch.cpp" => File.binread(File.join(__dir__, "src/central_dispatch.cpp")),
  "src/client.cpp" => File.binread(File.join(__dir__, "src/client.cpp")),
  "src/heartbeat.cpp" => File.binread(File.join(__dir__, "src/heartbeat.cpp")),
  "src/protocol.cpp" => File.binread(File.join(__dir__, "src/protocol.cpp")),
  "src/readiness.cpp" => File.binread(File.join(__dir__, "src/readiness.cpp")),
  "src/roomserver.cpp" => File.binread(File.join(__dir__, "src/roomserver.cpp")),
  "src/runtime.cpp" => File.binread(File.join(__dir__, "src/runtime.cpp")),
  "src/udp.cpp" => File.binread(File.join(__dir__, "src/udp.cpp")),
  "src/worldserver.cpp" => File.binread(File.join(__dir__, "src/worldserver.cpp")),
  "tests/machines.cpp" => File.binread(File.join(__dir__, "tests/machines.cpp")),
  "tests/protocol.cpp" => File.binread(File.join(__dir__, "tests/protocol.cpp")),
  "tests/udp.cpp" => File.binread(File.join(__dir__, "tests/udp.cpp")),
  "machines.rb" => File.binread(File.join(__dir__, "machines.rb")),
  "project.rb" => File.binread(File.join(__dir__, "project.rb"))
})
archive = Mobilis::EmbeddedArchive.unpack(payload).files
# Evaluate the repository-authored generators bundled with this example.
eval(archive.fetch("machines.rb"), TOPLEVEL_BINDING, "machines.rb", 1)
eval(archive.fetch("project.rb"), TOPLEVEL_BINDING, "project.rb", 1)
files = CoelacanthProject.build(archive)

Mobilis::DSL.generate("coelacanth") do
  dispatch = cpp_udp("central-dispatch",
    executable: "central_dispatch", project_files: files, port: 12373, health_command: "readiness")

  world = cpp_udp("worldserver",
    executable: "worldserver", project_files: files, port: 12383, health_command: "readiness",
    variables: {
      "WORLD_NAME" => "USWest2",
      "DISPATCH_HOST" => dispatch.name,
      "DISPATCH_PORT" => dispatch.port.to_s
    })
  connect from: world, to: dispatch

  room = cpp_udp("roomserver",
    executable: "roomserver", project_files: files, port: 12393,
    publish_port: true, health_command: "readiness",
    variables: {
      "ROOM_NAME" => "The_Brick_Road",
      "WORLD_HOST" => world.name,
      "WORLD_PORT" => world.port.to_s
    })
  connect from: room, to: world, force_skip_health_checks: true

  room_endpoint = {"ROOM_HOST" => room.name, "ROOM_PORT" => room.port.to_s}
  ticker = cpp_udp("heartbeat",
    executable: "heartbeat", project_files: files, variables: room_endpoint, health_command: "test -n \"$(find /tmp/coelacanth-ready -mmin -0.1 2>/dev/null)\"")
  connect from: ticker, to: room

  %w[MelX zYz DocVentur].each do |username|
    client = cpp_udp("client-#{username.downcase}",
      executable: "coelacanth", project_files: files,
      variables: room_endpoint.merge("PLAYER_NAME" => username),
      health_command: "test -n \"$(find /tmp/coelacanth-ready -mmin -0.1 2>/dev/null)\"")
    connect from: client, to: room
  end
end
