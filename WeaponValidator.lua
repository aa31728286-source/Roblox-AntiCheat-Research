--!strict
-- Generic server-owned weapon state helper.
-- The weapon server handler must call these functions before applying shots or damage.
-- Do not accept client-reported ammo, reload completion, damage, or fire timestamps.

local WeaponValidator = {}

export type WeaponConfig = {
    magazineSize: number,
    fireInterval: number,
    reloadSeconds: number,
}

type WeaponState = {
    ammo: number,
    lastShotAt: number,
    reloadingUntil: number,
}

local configs: {[string]: WeaponConfig} = {}
local states: {[number]: {[string]: WeaponState}} = {}

function WeaponValidator.RegisterWeapon(weaponId: string, config: WeaponConfig)
    assert(config.magazineSize > 0, "magazineSize must be positive")
    assert(config.fireInterval > 0, "fireInterval must be positive")
    assert(config.reloadSeconds >= 0, "reloadSeconds cannot be negative")
    configs[weaponId] = config
end

local function getState(player: Player, weaponId: string): (WeaponState?, WeaponConfig?)
    local config = configs[weaponId]
    if not config then
        return nil, nil
    end

    local playerStates = states[player.UserId]
    if not playerStates then
        playerStates = {}
        states[player.UserId] = playerStates
    end

    local state = playerStates[weaponId]
    if not state then
        state = {
            ammo = config.magazineSize,
            lastShotAt = 0,
            reloadingUntil = 0,
        }
        playerStates[weaponId] = state
    end

    return state, config
end

function WeaponValidator.CanFire(player: Player, weaponId: string, now: number?): (boolean, string?)
    local state, config = getState(player, weaponId)
    if not state or not config then
        return false, "Unknown weapon."
    end

    local currentTime = now or os.clock()
    if currentTime < state.reloadingUntil then
        return false, "Weapon is reloading."
    end
    if state.ammo <= 0 then
        return false, "Magazine is empty."
    end
    if currentTime - state.lastShotAt < config.fireInterval then
        return false, "Fire rate limit exceeded."
    end

    state.lastShotAt = currentTime
    state.ammo -= 1
    return true, nil
end

function WeaponValidator.StartReload(player: Player, weaponId: string, now: number?): (boolean, string?)
    local state, config = getState(player, weaponId)
    if not state or not config then
        return false, "Unknown weapon."
    end

    local currentTime = now or os.clock()
    if currentTime < state.reloadingUntil then
        return false, "Reload is already in progress."
    end
    if state.ammo >= config.magazineSize then
        return false, "Magazine is already full."
    end

    state.reloadingUntil = currentTime + config.reloadSeconds
    return true, nil
end

function WeaponValidator.CompleteReload(player: Player, weaponId: string, now: number?): (boolean, string?)
    local state, config = getState(player, weaponId)
    if not state or not config then
        return false, "Unknown weapon."
    end

    local currentTime = now or os.clock()
    if state.reloadingUntil == 0 or currentTime < state.reloadingUntil then
        return false, "Reload has not completed."
    end

    state.ammo = config.magazineSize
    state.reloadingUntil = 0
    return true, nil
end

function WeaponValidator.GetAmmo(player: Player, weaponId: string): number?
    local state = getState(player, weaponId)
    return state and state.ammo or nil
end

function WeaponValidator.ClearPlayer(player: Player)
    states[player.UserId] = nil
end

return WeaponValidator
