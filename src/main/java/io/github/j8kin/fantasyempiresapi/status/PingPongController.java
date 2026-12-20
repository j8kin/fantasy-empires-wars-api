package io.github.j8kin.fantasyempiresapi.status;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class PingPongController {

    @GetMapping("/ping")
    public String ping() {
        return "pong";
    }
}
