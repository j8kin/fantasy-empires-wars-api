package io.github.j8kin.fantasyempiresapi;

import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.Set;
import java.util.stream.Collectors;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.config.BeanDefinition;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.ClassPathScanningCandidateComponentProvider;
import org.springframework.core.type.filter.AnnotationTypeFilter;

/**
 * Guards the test split described in AGENTS.md: unit tests are named *Test and run in
 * `./gradlew test` without Docker; anything that starts a Spring context must be named *IT
 * and runs in `./gradlew integrationTest`. A @SpringBootTest class named *Test would run in
 * the wrong task and break unit-test runs and CI.
 */
class TestNamingConventionTest {

    private static final String BASE_PACKAGE = "io.github.j8kin.fantasyempiresapi";

    @Test
    void springBootTests_areNamedWithITSuffix() {
        var scanner = new ClassPathScanningCandidateComponentProvider(false);
        scanner.addIncludeFilter(new AnnotationTypeFilter(SpringBootTest.class));

        Set<String> misnamed = scanner.findCandidateComponents(BASE_PACKAGE).stream()
                .map(BeanDefinition::getBeanClassName)
                .filter(name -> !name.endsWith("IT"))
                .collect(Collectors.toSet());

        assertTrue(misnamed.isEmpty(),
                "@SpringBootTest classes must be named *IT (integration tests), but found: " + misnamed);
    }
}
