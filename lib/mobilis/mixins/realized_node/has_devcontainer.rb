# frozen_string_literal: true

module Mobilis
  module Mixins
    module RealizedNode
      module HasDevcontainer
        def devcontainer_workspace
          nil
        end

        def devcontainer_customizations
          {}
        end

        def devcontainer_tmpfs
          []
        end
      end
    end
  end
end
