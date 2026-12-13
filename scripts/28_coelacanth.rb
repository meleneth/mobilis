#!/usr/bin/env ruby
# frozen_string_literal: true

require "mobilis"
require_relative "28_coelacanth/project"

files = CoelacanthProject.from_directory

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
