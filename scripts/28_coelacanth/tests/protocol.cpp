#include "protocol.hpp"

#include <catch2/catch_test_macros.hpp>
#include <vector>

using namespace coelacanth;

TEST_CASE("every wire message round trips as its original type") {
    const std::vector<Message> messages{
        RegisterWorld{"USWest2"}, RegisterRoom{"The_Brick_Road"},
        Registered{"USWest2"}, Login{"MelX"}, Admitted{"MelX"},
        Heartbeat{"zYz"}, Acknowledged{"zYz"}, ReadinessQuery{}, Ready{}, NotReady{}, Tick{}, TickAcknowledged{}
    };
    for (const auto& message : messages) {
        const auto decoded = decode(encode(message));
        REQUIRE(decoded.has_value());
        CHECK(*decoded == message);
    }
}

TEST_CASE("malformed datagrams never become events") {
    for (const auto* invalid : {"", "COEL/2 LOGIN MelX", "COEL/1 LOGIN",
         "COEL/1 LOGIN ", "COEL/1 LOGIN Mel X", "COEL/1 LOGIN MelX\n",
         "COEL/1 UNKNOWN MelX", "COEL/1 READY extra", "COEL/1 STATUS ",
         "COEL/1 EXPIRED MelX"}) {
        CAPTURE(invalid);
        CHECK_FALSE(decode(invalid).has_value());
    }
    CHECK_FALSE(decode(std::string("COEL/1 LOGIN a\0b", 16)).has_value());
    CHECK_FALSE(decode("COEL/1 LOGIN " + std::string(65, 'x')).has_value());
}

TEST_CASE("outgoing identities obey the same grammar") {
    CHECK_THROWS(encode(Login{""}));
    CHECK_THROWS(encode(Login{"two words"}));
    CHECK_THROWS(encode(Login{std::string(65, 'x')}));
    CHECK(encode(Login{"DocVentur"}) == "COEL/1 LOGIN DocVentur");
    CHECK(decode(encode(Login{std::string(64, 'x')})).has_value());
}
