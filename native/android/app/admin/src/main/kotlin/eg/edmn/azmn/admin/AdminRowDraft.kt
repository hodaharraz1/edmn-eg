package eg.edmn.azmn.admin

/**
 * Whether opening a row's note field must start empty.
 *
 * ADMIN-NOTECLEAR-01: Safety and Classifieds each keep one `mutableStateOf("")` for the whole list. Opening a second row
 * left the first row's words in the field, so a decision taken on the second row was recorded with the first row's
 * justification - a safety removal, or a rejected ad, carrying a sentence written about something else.
 *
 * The iOS twin already clears the draft before it presents one (`AdminViews.swift`, `openDecision` and the classifieds
 * decline button), and both screens here already clear it after a decision succeeds (`perform`); the only gap was the
 * switch from one row to another. A row that is already open keeps what was typed: tapping it again is not a new draft.
 */
fun rowFieldStartsEmpty(openFor: String?, next: String): Boolean = openFor != next
