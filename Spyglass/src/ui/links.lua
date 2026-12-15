---@type string, Spyglass
local _, app = ...

app.ui = app.ui or {}

---@param link string
---@return boolean handled
function app.ui.HandleModifiedLinkClick(link)
    if InCombatLockdown() and IsModifiedClick("CHATLINK") then
        local editBox = ChatFrameUtil.GetActiveWindow()
        if editBox then
            -- Forever's InsertLink also refocuses the chat box, which can be blocked in combat.
            editBox:Insert(link)
            return true
        end
    end
    return HandleModifiedItemClick(link)
end
