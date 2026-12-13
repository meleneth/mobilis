#include "udp.hpp"

#include <catch2/catch_test_macros.hpp>
#include <chrono>
#include <string>

using namespace coelacanth;
using namespace std::chrono_literals;

TEST_CASE("UDP round trip preserves peer and binary payload") {
    UdpSocket receiver;
    UdpSocket sender;
    const auto destination = Peer::resolve("127.0.0.1", receiver.port());
    const std::string payload("a\0b", 3);
    sender.send(destination, payload);
    const auto packet = receiver.receive(500ms);
    REQUIRE(packet.has_value());
    CHECK(packet->payload == payload);
    CHECK(packet->sender == Peer::resolve("127.0.0.1", sender.port()));
    receiver.send(packet->sender, "ack");
    const auto reply = sender.receive(500ms);
    REQUIRE(reply.has_value());
    CHECK(reply->payload == "ack");
}

TEST_CASE("UDP idle receive has a deadline") {
    UdpSocket socket;
    CHECK_FALSE(socket.receive(10ms).has_value());
}

TEST_CASE("UDP rejects oversized local messages") {
    UdpSocket socket;
    CHECK_THROWS(socket.send(Peer::resolve("127.0.0.1", socket.port()),
                             std::string(UdpSocket::max_payload + 1, 'x')));
}
