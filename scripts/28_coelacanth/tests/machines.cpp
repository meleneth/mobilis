#include "registration_machine.hpp"
#include "client_machine.hpp"

#include <catch2/catch_test_macros.hpp>

namespace sml = boost::sml;

TEST_CASE("registration requires confirmation and expires") {
    namespace fsm = Registration_fsm;
    sml::sm<fsm::Registration> machine;
    CHECK(machine.is(sml::state<fsm::state_unregistered>));
    CHECK_FALSE(machine.process_event(fsm::event_expired{}));
    REQUIRE(machine.process_event(fsm::event_confirmed{}));
    CHECK(machine.is(sml::state<fsm::state_registered>));
    REQUIRE(machine.process_event(fsm::event_confirmed{}));
    REQUIRE(machine.process_event(fsm::event_expired{}));
    CHECK(machine.is(sml::state<fsm::state_unregistered>));
}

TEST_CASE("client readiness requires admission and heartbeat acknowledgement") {
    namespace fsm = Client_fsm;
    unsigned attempts = 0;
    sml::sm<fsm::Client> machine{attempts};
    CHECK_FALSE(machine.process_event(fsm::event_acknowledged{}));
    REQUIRE(machine.process_event(fsm::event_start{}));
    REQUIRE(machine.process_event(fsm::event_start{}));
    CHECK(attempts == 2);
    CHECK(machine.is(sml::state<fsm::state_awaiting_admission>));
    CHECK_FALSE(machine.process_event(fsm::event_acknowledged{}));
    REQUIRE(machine.process_event(fsm::event_accepted{}));
    CHECK(machine.is(sml::state<fsm::state_admitted>));
    REQUIRE(machine.process_event(fsm::event_acknowledged{}));
    CHECK(machine.is(sml::state<fsm::state_active>));
    REQUIRE(machine.process_event(fsm::event_expired{}));
    CHECK(machine.is(sml::state<fsm::state_disconnected>));
    CHECK_FALSE(machine.process_event(fsm::event_accepted{}));
    REQUIRE(machine.process_event(fsm::event_start{}));
    CHECK(attempts == 3);
}
