# frozen_string_literal: true

module Mobilis
  module Realized
    class GoHTTP < HTTPApplication
      Mobilis::Node::GoHTTP.realized_class = self

      def service_writer
        Mobilis::ServiceWriter::GoHTTP
      end
    end
  end
end
