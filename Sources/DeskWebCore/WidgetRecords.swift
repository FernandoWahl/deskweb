/// O que os widgets registram: tudo o que gravam no `localStorage` com este começo de chave vai no backup, sem o app
/// conhecer o widget (docs/WIDGETS.md). O app do Windows faz o mesmo em web/src/settings/records.ts.
public enum WidgetRecords {
    public static let prefix = "deskweb.registros."

    /// Corpos para `callAsyncJavaScript`, com `prefix` e `records` como argumentos.
    public static let readScript = """
    return Object.fromEntries(Object.entries(localStorage).filter(([key]) => key.startsWith(prefix)))
    """

    /// Sem espaço no meio da troca: volta ao que era e avisa.
    public static let replaceScript = """
    const own = () => Object.entries(localStorage).filter(([key]) => key.startsWith(prefix))
    const swap = (entries) => {
      own().forEach(([key]) => localStorage.removeItem(key))
      entries.forEach(([key, value]) => localStorage.setItem(key, value))
    }
    const before = own()
    try { swap(Object.entries(records)) } catch (error) { swap(before); throw error }
    """
}
