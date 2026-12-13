#pragma once

#include <chrono>
#include <cstdint>
#include <netinet/in.h>
#include <optional>
#include <string>
#include <string_view>

namespace coelacanth {
struct Peer {
    sockaddr_in address{};
    static Peer resolve(std::string_view host, std::uint16_t port);
    bool operator==(const Peer& other) const noexcept;
};

struct Datagram {
    Peer sender;
    std::string payload;
};

class UdpSocket {
public:
    explicit UdpSocket(std::uint16_t port = 0);
    ~UdpSocket();
    UdpSocket(const UdpSocket&) = delete;
    UdpSocket& operator=(const UdpSocket&) = delete;
    UdpSocket(UdpSocket&&) = delete;
    UdpSocket& operator=(UdpSocket&&) = delete;

    std::uint16_t port() const;
    void send(const Peer& peer, std::string_view payload) const;
    std::optional<Datagram> receive(std::chrono::milliseconds timeout) const;

    static constexpr std::size_t max_payload = 1200;

private:
    int fd_ = -1;
};
}
