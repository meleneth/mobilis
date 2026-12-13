# frozen_string_literal: true

# Generate state machines using Feral, not handwritten transition tables.
# The consumer supplies Feral::SML before loading this file.
module CoelacanthMachines
  def self.registration
    Feral::SML.machine("Registration") do
      state :unregistered, initial: true
      state :registered
      event :confirmed
      event :expired
      transition :unregistered, :confirmed, to: :registered
      transition :registered, :confirmed, to: :registered
      transition :registered, :expired, to: :unregistered
    end
  end

  def self.client
    Feral::SML.machine("Client") do
      state :disconnected, initial: true
      state :awaiting_admission
      state :admitted
      state :active
      event :start
      event :accepted
      event :acknowledged
      event :expired

      action :begin_session, parameters: "unsigned& attempts", body: <<~CPP
        ++attempts;
      CPP

      transition :disconnected, :start, to: :awaiting_admission, action: :begin_session
      transition :awaiting_admission, :start, to: :awaiting_admission, action: :begin_session
      transition :awaiting_admission, :accepted, to: :admitted
      transition :admitted, :acknowledged, to: :active
      transition :active, :acknowledged, to: :active
      transition :awaiting_admission, :expired, to: :disconnected
      transition :admitted, :expired, to: :disconnected
      transition :active, :expired, to: :disconnected
    end
  end
end
