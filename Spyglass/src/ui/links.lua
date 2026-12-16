---@type string, Spyglass
local _, app = ...

app.ui = app.ui or {}

---@param link string
---@return boolean handled
function app.ui.HandleModifiedLinkClick(link)
    if not IsModifiedClick("CHATLINK") then
        return HandleModifiedItemClick(link)
    end

    local editBox = ChatFrameUtil.GetActiveWindow()
    if not editBox then
        return false
    end

    editBox:Insert(link)
    return true
end
