package com.texthyper.app.api

interface ApiClient {
    /** Whether a new account is free for good, for the sign-in screen. */
    suspend fun foundingOffer(): FoundingOffer

    suspend fun requestLoginCode(email: String)

    /** Returns the token. */
    suspend fun signIn(email: String, code: String, deviceName: String): String
    suspend fun signOut()

    /** Step one of deleting the account: a six-digit code goes to its address. */
    suspend fun requestDeletionCode()

    /** Step two: the code deletes the account and everything in it. */
    suspend fun deleteAccount(code: String)

    suspend fun sync(since: Long?): SyncResponse

    /**
     * The server's full-text search, best matches first: up to 200, with the
     * last word matched from its start, for searching while typing.
     */
    suspend fun search(query: String): List<ArticleDto>
    suspend fun article(id: String): ArticleDto
    suspend fun saveArticle(input: SaveArticleInput): ArticleDto
    suspend fun updateArticle(id: String, patch: ArticlePatch): ArticleDto
    suspend fun deleteArticle(id: String)
    suspend fun reportArticle(id: String, input: ArticleReportInput)

    /** Counts what the What's New or review screen did. */
    suspend fun recordPromptEvent(event: PromptEvent)

    suspend fun createHighlight(articleId: String, input: HighlightInput): HighlightDto
    suspend fun updateHighlight(id: String, input: HighlightInput): HighlightDto
    suspend fun deleteHighlight(id: String)

    suspend fun createFolder(name: String): FolderDto

    suspend fun download(url: String): ByteArray
}
