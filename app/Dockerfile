# Demo Java workload — deliberately does NOT set any -XX heap flags:
# the Kyverno mutate policy injects JAVA_TOOL_OPTIONS at admission time.
FROM eclipse-temurin:17-jdk AS build
WORKDIR /src
COPY src/Main.java .
RUN javac Main.java

FROM eclipse-temurin:17-jre
RUN useradd --uid 10001 --user-group --home-dir /app appuser
WORKDIR /app
COPY --from=build /src/*.class /app/
USER 10001
EXPOSE 8080
ENTRYPOINT ["java", "-cp", "/app", "Main"]
