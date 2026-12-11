// QA-only fragment: insert before the original cfg branch in W5Q_Chat.
// The original `if action == "cfg"` must become `elseif`.
// Known static data, not an implementation of QF encoding or CRC in JASS.
// One chat callback returns exactly one message; no units are touched.
    if action == "qf" and b == "" then
        if a == "0" then
            call W5Q_Send("QF1 017 00 03 28BC5CA9 51317C477C377C347C302E30")
        elseif a == "1" then
            call W5Q_Send("QF1 017 01 03 28BC5CA9 307C31322E33347C4E417C2D")
        elseif a == "2" then
            call W5Q_Send("QF1 017 02 03 28BC5CA9 317C307C31")
        else
            call W5Q_Send("QF1 ERROR RANGE")
        endif
// followed by: elseif action == "cfg" and a == "" then
