#include "runtime.hpp"
#include <chrono>
#include <exception>
#include <iostream>

int main() {
    using namespace coelacanth;
    using namespace std::chrono_literals;
    try {
        UdpSocket socket;
        const auto peer = Peer::resolve("127.0.0.1", env_port("PORT"));
        send_message(socket, peer, ReadinessQuery{});
        const auto reply = receive_message(socket, 500ms);
        return reply && reply->sender == peer && std::holds_alternative<Ready>(reply->message) ? 0 : 1;
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
