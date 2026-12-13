# frozen_string_literal: true

require "fileutils"
require "dast"

module Mobilis
  module ServiceWriter
    class CppUDP < Mobilis::Base::ServiceWriter
      def write
        node = realized_node.config_node
        executable = node.executable
        port = node.port
        node.project_files.each do |path, bytes|
          FileUtils.mkdir_p(File.dirname(path))
          File.binwrite(path, bytes)
        end
        document = DAST.build do
          from Mobilis::ContainerVersions::DEBIAN, as: "build" do
            apt_install %w[g++ cmake ninja-build git ca-certificates], upgrade: false
            workdir "/src"
            append_copy ".", "."
            append_run "cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release && cmake --build build && ctest --test-dir build --output-on-failure --no-tests=error"
          end
          from Mobilis::ContainerVersions::DEBIAN do
            apt_install %w[libstdc++6], upgrade: false
            append_copy "/src/build/#{executable}", "/usr/local/bin/#{executable}", from: "build"
            append_copy "/src/build/readiness", "/usr/local/bin/readiness", from: "build" if node.health_command == "readiness"
            user "65532:65532"
            expose port, protocol: "udp" if port
            cmd ["/usr/local/bin/#{executable}"]
          end
        end
        File.binwrite("Dockerfile", document.to_source)
        realized_node.each_model_of_type(Mobilis::Model::File, &:write_file)
      end
    end
  end
end
