package io.github.j8kin.fantasyempiresapi.status;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.junit.jupiter.api.Test;

/** Unit test: plain object, no Spring context, no database. */
class PingPongControllerTest {

    @Test
    void ping_returnsPong() {
        assertEquals("pong", new PingPongController().ping());
    }
}
