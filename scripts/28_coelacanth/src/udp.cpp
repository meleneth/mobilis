#include "udp.hpp"

#include <arpa/inet.h>
#include <array>
#include <cerrno>
#include <climits>
#include <memory>
#include <netdb.h>
#include <poll.h>
#include <stdexcept>
#include <system_error>
#include <sys/socket.h>
#include <unistd.h>

namespace coelacanth {
namespace {
[[noreturn]] void socket_error(const char* operation) {
    throw std::system_error(errno, std::generic_category(), operation);
}
}

Peer Peer::resolve(std::string_view host, std::uint16_t port) {
    if (host.empty() || host.find('\0') != std::string_view::npos || port == 0)
        throw std::invalid_argument("invalid UDP endpoint");
    const std::string hostname(host);
    const auto service = std::to_string(port);
    addrinfo hints{};
    hints.ai_family = AF_INET;
    hints.ai_socktype = SOCK_DGRAM;
    addrinfo* addresses = nullptr;
    const int result = getaddrinfo(hostname.c_str(), service.c_str(), &hints, &addresses);
    if (result != 0) throw std::runtime_error(gai_strerror(result));
    const std::unique_ptr<addrinfo, decltype(&freeaddrinfo)> owner(addresses, freeaddrinfo);
    if (!addresses || addresses->ai_addrlen != sizeof(sockaddr_in))
        throw std::runtime_error("missing IPv4 endpoint");
    Peer peer;
    peer.address = *reinterpret_cast<const sockaddr_in*>(addresses->ai_addr);
    return peer;
}

bool Peer::operator==(const Peer& other) const noexcept {
    return address.sin_family == other.address.sin_family &&
           address.sin_port == other.address.sin_port &&
           address.sin_addr.s_addr == other.address.sin_addr.s_addr;
}

UdpSocket::UdpSocket(std::uint16_t port) {
    fd_ = socket(AF_INET, SOCK_DGRAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0);
    if (fd_ < 0) socket_error("socket");
    sockaddr_in local{};
    local.sin_family = AF_INET;
    local.sin_addr.s_addr = htonl(INADDR_ANY);
    local.sin_port = htons(port);
    if (bind(fd_, reinterpret_cast<const sockaddr*>(&local), sizeof(local)) < 0) {
        const int error = errno;
        close(fd_);
        throw std::system_error(error, std::generic_category(), "bind");
    }
}

UdpSocket::~UdpSocket() { close(fd_); }

std::uint16_t UdpSocket::port() const {
    sockaddr_in local{};
    socklen_t length = sizeof(local);
    if (getsockname(fd_, reinterpret_cast<sockaddr*>(&local), &length) < 0)
        socket_error("getsockname");
    return ntohs(local.sin_port);
}

void UdpSocket::send(const Peer& peer, std::string_view payload) const {
    if (payload.size() > max_payload) throw std::length_error("UDP payload too large");
    const auto sent = sendto(fd_, payload.data(), payload.size(), 0,
                             reinterpret_cast<const sockaddr*>(&peer.address), sizeof(peer.address));
    if (sent < 0) socket_error("sendto");
    if (static_cast<std::size_t>(sent) != payload.size())
        throw std::runtime_error("incomplete UDP send");
}

std::optional<Datagram> UdpSocket::receive(std::chrono::milliseconds timeout) const {
    if (timeout.count() < 0 || timeout.count() > INT_MAX)
        throw std::invalid_argument("invalid receive timeout");
    const auto deadline = std::chrono::steady_clock::now() + timeout;
    pollfd descriptor{fd_, POLLIN, 0};
    for (;;) {
        const auto remaining = std::chrono::ceil<std::chrono::milliseconds>(
            deadline - std::chrono::steady_clock::now());
        const auto wait = remaining.count() > 0 ? static_cast<int>(remaining.count()) : 0;
        const int result = poll(&descriptor, 1, wait);
        if (result == 0) return std::nullopt;
        if (result < 0) {
            if (errno != EINTR) socket_error("poll");
            if (std::chrono::steady_clock::now() >= deadline) return std::nullopt;
            continue;
        }
        if (descriptor.revents & (POLLERR | POLLHUP | POLLNVAL))
            throw std::runtime_error("UDP poll failure");
        std::array<char, max_payload> bytes{};
        Datagram packet;
        socklen_t length = sizeof(packet.sender.address);
        const auto count = recvfrom(fd_, bytes.data(), bytes.size(), MSG_TRUNC,
                                    reinterpret_cast<sockaddr*>(&packet.sender.address), &length);
        if (count < 0) {
            if (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) socket_error("recvfrom");
        } else if (static_cast<std::size_t>(count) <= bytes.size()) {
            packet.payload.assign(bytes.data(), static_cast<std::size_t>(count));
            return packet;
        }
        if (std::chrono::steady_clock::now() >= deadline) return std::nullopt;
    }
}
}
