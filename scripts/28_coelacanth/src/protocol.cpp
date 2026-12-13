#include "protocol.hpp"

#include <stdexcept>
#include <type_traits>

namespace coelacanth {
namespace {
constexpr std::string_view prefix = "COEL/1 ";

bool valid_identity(std::string_view value) {
    if (value.empty() || value.size() > 64) return false;
    for (const char ch : value) {
        if (!((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
              (ch >= '0' && ch <= '9') || ch == '_' || ch == '-'))
            return false;
    }
    return true;
}

std::string frame(std::string_view command, std::string_view identity) {
    if (!valid_identity(identity)) throw std::invalid_argument("invalid protocol identity");
    return std::string(prefix) + std::string(command) + " " + std::string(identity);
}
}

std::string encode(const Message& message) {
    return std::visit([](const auto& event) -> std::string {
        using T = std::decay_t<decltype(event)>;
        if constexpr (std::is_same_v<T, RegisterWorld>) return frame("WORLD", event.name);
        else if constexpr (std::is_same_v<T, RegisterRoom>) return frame("ROOM", event.name);
        else if constexpr (std::is_same_v<T, Registered>) return frame("REGISTERED", event.name);
        else if constexpr (std::is_same_v<T, Login>) return frame("LOGIN", event.username);
        else if constexpr (std::is_same_v<T, Admitted>) return frame("ADMITTED", event.username);
        else if constexpr (std::is_same_v<T, Heartbeat>) return frame("HEARTBEAT", event.identity);
        else if constexpr (std::is_same_v<T, Acknowledged>) return frame("ACK", event.identity);
        else if constexpr (std::is_same_v<T, ReadinessQuery>) return std::string(prefix) + "STATUS";
        else if constexpr (std::is_same_v<T, Ready>) return std::string(prefix) + "READY";
        else if constexpr (std::is_same_v<T, NotReady>) return std::string(prefix) + "NOT_READY";
        else if constexpr (std::is_same_v<T, Tick>) return std::string(prefix) + "TICK";
        else if constexpr (std::is_same_v<T, TickAcknowledged>) return std::string(prefix) + "TICK_ACK";
    }, message);
}

std::optional<Message> decode(std::string_view bytes) {
    if (!bytes.starts_with(prefix) || bytes.size() > 96) return std::nullopt;
    bytes.remove_prefix(prefix.size());
    if (bytes == "STATUS") return ReadinessQuery{};
    if (bytes == "READY") return Ready{};
    if (bytes == "NOT_READY") return NotReady{};
    if (bytes == "TICK") return Tick{};
    if (bytes == "TICK_ACK") return TickAcknowledged{};
    const auto separator = bytes.find(' ');
    if (separator == std::string_view::npos) return std::nullopt;
    const auto command = bytes.substr(0, separator);
    const auto identity = bytes.substr(separator + 1);
    if (!valid_identity(identity)) return std::nullopt;
    if (command == "WORLD") return RegisterWorld{std::string(identity)};
    if (command == "ROOM") return RegisterRoom{std::string(identity)};
    if (command == "REGISTERED") return Registered{std::string(identity)};
    if (command == "LOGIN") return Login{std::string(identity)};
    if (command == "ADMITTED") return Admitted{std::string(identity)};
    if (command == "HEARTBEAT") return Heartbeat{std::string(identity)};
    if (command == "ACK") return Acknowledged{std::string(identity)};
    return std::nullopt;
}
}
