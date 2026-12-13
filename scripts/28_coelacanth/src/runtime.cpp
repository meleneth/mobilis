#include "runtime.hpp"
#include <charconv>
#include <csignal>
#include <cstdlib>
#include <stdexcept>

namespace coelacanth {
namespace {
volatile std::sig_atomic_t stopped = 0;
void stop(int) { stopped = 1; }
}
std::string required_env(const char* name) {
    const char* value = std::getenv(name);
    if (!value || !*value) throw std::runtime_error(std::string("missing environment: ") + name);
    return value;
}
std::uint16_t env_port(const char* name) {
    const auto value = required_env(name);
    unsigned port = 0;
    const auto [end, error] = std::from_chars(value.data(), value.data() + value.size(), port);
    if (error != std::errc{} || end != value.data() + value.size() || port == 0 || port > 65535)
        throw std::runtime_error(std::string("invalid port: ") + name);
    return static_cast<std::uint16_t>(port);
}
Peer env_peer(const char* host, const char* port) {
    return Peer::resolve(required_env(host), env_port(port));
}
void send_message(const UdpSocket& socket, const Peer& peer, const Message& message) {
    socket.send(peer, encode(message));
}
std::optional<Received> receive_message(const UdpSocket& socket, std::chrono::milliseconds timeout) {
    auto packet = socket.receive(timeout);
    if (!packet) return std::nullopt;
    auto message = decode(packet->payload);
    if (!message) return std::nullopt;
    return Received{packet->sender, std::move(*message)};
}
bool running() noexcept { return stopped == 0; }
void install_signals() {
    if (std::signal(SIGTERM, stop) == SIG_ERR || std::signal(SIGINT, stop) == SIG_ERR)
        throw std::runtime_error("cannot install signal handlers");
}
}
