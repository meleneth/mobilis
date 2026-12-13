#pragma once
#include "udp.hpp"
#include "protocol.hpp"
#include <chrono>
#include <optional>
#include <string>

namespace coelacanth {
std::string required_env(const char* name);
std::uint16_t env_port(const char* name);
Peer env_peer(const char* host, const char* port);
void send_message(const UdpSocket& socket, const Peer& peer, const Message& message);
struct Received {
    Peer sender;
    Message message;
};
std::optional<Received> receive_message(const UdpSocket& socket, std::chrono::milliseconds timeout);
bool running() noexcept;
void install_signals();
}
