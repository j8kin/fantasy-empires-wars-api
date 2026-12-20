package io.github.j8kin.fantasyempiresapi;

import org.springframework.boot.SpringApplication;

public class TestFantasyEmpiresAPIApplication {

    static void main(String[] args) {
        SpringApplication.from(FantasyEmpiresAPIApplication::main).with(TestcontainersConfiguration.class).run(args);
    }

}
