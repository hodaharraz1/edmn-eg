package eg.edmn.azmn.core.session

/** Where the session lives between launches. One implementation per platform storage; a fake in tests. */
interface SessionStore {
    fun read(): AzmnSession?

    fun write(session: AzmnSession)

    fun clear()

    /**
     * The per-installation id the server rate-limits and binds devices to. Generated once, then kept: it must survive
     * sign-out, because it identifies the installation, not the user.
     */
    fun installationId(): String
}
