#pragma once

#include <optional>
#include <string>
#include <string_view>
#include <variant>

namespace coelacanth {
struct RegisterWorld { std::string name; bool operator==(const RegisterWorld&) const = default; };
struct RegisterRoom { std::string name; bool operator==(const RegisterRoom&) const = default; };
struct Registered { std::string name; bool operator==(const Registered&) const = default; };
struct Login { std::string username; bool operator==(const Login&) const = default; };
struct Admitted { std::string username; bool operator==(const Admitted&) const = default; };
struct Heartbeat { std::string identity; bool operator==(const Heartbeat&) const = default; };
struct Acknowledged { std::string identity; bool operator==(const Acknowledged&) const = default; };
struct ReadinessQuery { bool operator==(const ReadinessQuery&) const = default; };
struct Ready { bool operator==(const Ready&) const = default; };
struct NotReady { bool operator==(const NotReady&) const = default; };

struct Tick { bool operator==(const Tick&) const = default; };
struct TickAcknowledged { bool operator==(const TickAcknowledged&) const = default; };

using Message = std::variant<RegisterWorld, RegisterRoom, Registered, Login,
                             Admitted, Heartbeat, Acknowledged, ReadinessQuery,
                             Ready, NotReady, Tick, TickAcknowledged>;

// Local timer event, deliberately not representable on the network.
struct SessionExpired {};

std::string encode(const Message& message);
std::optional<Message> decode(std::string_view bytes);
}
