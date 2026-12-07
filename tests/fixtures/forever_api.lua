-- GENERATED FILE - do not edit by hand.
-- Source: Blizzard_APIDocumentationGenerated, wow-ui-source branch 'forever', build 1.60.1.71139.
-- Regenerate with scripts/dev/gen_api_manifest.lua.
-- 642 documentation files, 5147 functions, 1816 events, 76 widget script objects.
-- stylua: ignore
return {
    build = "1.60.1.71139",
    functions = {
        [""] =
            {
                "AbbreviateLargeNumbers AbbreviateNumbers AcceptAreaSpiritHeal AcceptGuild AcceptResurrect",
                "AddSourceLocationExclude Ambiguate AreClassRolesSoftSuggestions AreDangerousScriptsAllowed",
                "AssistUnit AttackTarget AutoEquipCursorItem BeginTrade BreakUpLargeNumbers",
                "CalculateStringEditDistance CanBeRaidTarget CanChangePlayerDifficulty CanDualWield",
                "CanEjectPassengerFromSeat CanInspect CanLootUnit CanMapChangeDifficulty CanPortGraveyard",
                "CanShowResetInstances CanShowSetRoleButton CanSwitchVehicleSeat CanUpgradeToCurrentExpansion",
                "CancelAreaSpiritHeal CancelLogout CancelPendingEquip CancelPreloadingMovie CancelTrade",
                "CaseAccentInsensitiveParse CheckInteractDistance CheckTalentMasterDist CinematicFinished",
                "CinematicStarted ClassicExpansionAtLeast ClassicExpansionAtMost ClearCursor ClearCursorHoveredItem",
                "ClearFocus ClearOutage ClearPendingBindConversionItem ClearRaidMarker ClearTarget",
                "ClosestGameObjectPosition ClosestUnitPosition ConfirmTalentWipe ConsoleEcho ConsoleExec",
                "ConsoleGetAllCommands ConsoleGetColorFromType ConsoleGetFontHeight ConsoleIsActive",
                "ConsolePrintAllMatchingCommands ConsoleSetFontHeight ConvertItemToBindToAccount CopyToClipboard",
                "CreateAbbreviateConfig CreateFontFamily CreateFrameWithOptions CreateFromMixins CreateSecureDelegate",
                "CreateUnitHealPredictionCalculator CreateWindow CursorHasItem CursorHasMacro CursorHasMoney",
                "CursorHasSpell DeclineGuild DeclineName DeclineResurrect DeleteCursorItem DestroyTotem Dismount",
                "DoesCurrentLocaleSellExpansionLevels DropCursorMoney EjectPassengerFromSeat EquipCursorItem",
                "EquipPendingItem FlashClientIcon FocusUnit FollowUnit ForceLogout ForceQuit GetAccountExpansionLevel",
                "GetAddOnCPUUsage GetAddOnMemoryUsage GetAllowLowLevelRaid GetAllowRecentAlliesSeeLocation",
                "GetAreaSpiritHealerTime GetAreaText GetArenaOpponentSpec GetArmorPenetration GetAttackPowerForStat",
                "GetAutoDeclineGuildInvites GetAutoDeclineNeighborhoodInvites GetAvailableBandwidth",
                "GetAvailableLocaleInfo GetAvailableLocales GetAvoidance GetBackgroundLoadingStatus",
                "GetBaseDifficultyID GetBillingTimeRested GetBindLocation GetBlockChance GetBuildInfo GetBuildOption",
                "GetCallstackHeight GetCameraFOVDefaults GetCemeteryPreference GetClassicExpansionLevel",
                "GetClientDisplayExpansionLevel GetCollapsingStarCost GetCombatRating GetCombatRatingBonus",
                "GetCombatRatingBonusForCombatRatingValue GetComboPoints GetCorpseRecoveryDelay GetCorruption",
                "GetCorruptionResistance GetCreditsDisplayInfo GetCritChance GetCritChanceFromStat",
                "GetCritChanceProvidesParryEffect GetCurrentCinematicSummary GetCurrentEventID GetCurrentRegion",
                "GetCurrentRegionName GetCurrentTitle GetCursorCenterPosition GetCursorDelta GetCursorInfo",
                "GetCursorMoney GetCursorPosition GetDefaultScale GetDifficultyInfo GetDodgeChance",
                "GetDodgeChanceFromAttribute GetDownloadedPercentage GetDungeonDifficultyID GetErrorCallstackHeight",
                "GetEventCPUUsage GetEventTime GetEvictionTimeRemaining GetExpansionDisplayInfo GetExpansionForLevel",
                "GetExpansionLevel GetExpansionTrialInfo GetExpertise GetExpertisePercent GetFileIDFromPath",
                "GetFileStreamingStatus GetFontInfo GetFonts GetForbiddenObjectTable GetFrameCPUUsage GetFramerate",
                "GetFunctionCPUUsage GetGameMessageInfo GetGameTime GetGlancingBlowChance GetGlancingBlowPenalty",
                "GetHaste GetHealthRegen GetHealthRegenFromSpirit GetHitModifier GetInstanceBootTimeRemaining",
                "GetInstanceInfo GetInstanceLockTimeRemaining GetInstanceLockTimeRemainingEncounter",
                "GetJailersTowerLevel GetLegacyRaidDifficultyID GetLifesteal GetLocalGameTime GetLocale",
                "GetLootSpecialization GetManaRegen GetManaRegenFromSpirit GetMastery GetMasteryEffect",
                "GetMaxLevelForExpansionLevel GetMaxLevelForLatestExpansion GetMaxLevelForPlayerExpansion",
                "GetMaxPlayerLevel GetMaximumExpansionLevel GetMeleeHaste GetMinimapZoneText GetMinimumExpansionLevel",
                "GetMirrorTimerInfo GetMirrorTimerProgress GetModResilienceDamageReduction GetMoney",
                "GetMouseButtonClicked GetMouseButtonName GetMouseFoci GetMovieDownloadProgress GetNativeRealmID",
                "GetNegativeCorruptionEffectInfo GetNetIpTypes GetNetStats GetNextAvailableRaidTargetMarkerIndex",
                "GetNormalizedRealmName GetNumDeclensionSets GetNumExpansions GetNumTitles GetNumTotemSlots",
                "GetOSLocale GetOffhandHitModifier GetOverrideAPBySpellPower GetOverrideSpellPowerByAP GetPVPDesired",
                "GetPVPGearStatRules GetPVPLifetimeStats GetPVPSessionStats GetPVPTimer GetPVPYesterdayStats",
                "GetParryChance GetParryChanceFromAttribute GetPetCritChance GetPetDodgeChance",
                "GetPetHitChanceModifier GetPetMeleeHaste GetPetSpellBonusDamage GetPetSpellHitChanceModifier",
                "GetPhysicalScreenSize GetPlayerFacing GetPlayerInfoByGUID GetPowerRegen GetPowerRegenForPowerType",
                "GetProtocolTypes GetPvpPowerDamage GetPvpPowerHealing GetRaidDifficultyID GetRaidTargetIndex",
                "GetRangedAttackPowerForStat GetRangedCritChance GetRangedHaste GetRangedHitModifier GetRealZoneText",
                "GetRealmID GetRealmName GetReleaseTimeRemaining GetResSicknessDuration GetRestState",
                "GetRestrictedAccountData GetRuneCooldown GetRuneCount GetScreenDPIScale GetScreenHeight",
                "GetScreenWidth GetScriptBucketThrottleLimits GetScriptCPUUsage GetSecondsUntilParentalControlsKick",
                "GetServerExpansionLevel GetServerTime GetSessionTime GetSheathState GetShieldBlock GetSourceLocation",
                "GetSpecializationInfoForClassID GetSpecializationInfoForSpecID GetSpecializationNameForSpecID",
                "GetSpecializationSystem GetSpeed GetSpellBonusDamage GetSpellBonusHealing GetSpellCritChance",
                "GetSpellCritChanceFromStat GetSpellHitModifier GetSpellPenetration GetStringFromModifiers",
                "GetSturdiness GetSubZoneText GetTaxiBenchmarkMode GetThreatStatusColor GetTickTime GetTime",
                "GetTimePreciseSec GetTitleName GetTotemCannotDismiss GetTotemDuration GetTotemInfo GetTotemTimeLeft",
                "GetUICameraInfo GetUnitChargedPowerPoints GetUnitEmpowerHoldAtMaxTime GetUnitEmpowerMinHoldTime",
                "GetUnitEmpowerStageDuration GetUnitHealthModifier GetUnitMaxHealthModifier GetUnitPowerBarInfo",
                "GetUnitPowerBarInfoByID GetUnitPowerBarStrings GetUnitPowerBarStringsByID GetUnitPowerBarTextureInfo",
                "GetUnitPowerBarTextureInfoByID GetUnitPowerModifier GetUnitSpeed",
                "GetUnitTotalModifiedMaxHealthPercent GetUpgradeExpansionLevel GetVehicleUIIndicator",
                "GetVehicleUIIndicatorSeat GetVersatilityBonus GetXPExhaustion GetZoneText HasAPEffectsSpellPower",
                "HasDualWieldPenalty HasFullControl HasIgnoreDualWieldWeapon HasKey HasLootSpecializations",
                "HasNoReleaseAura HasSPEffectsAttackPower InCinematic InCombatLockdown InitiateRolePoll InitiateTrade",
                "Is64BitClient IsAccountSecured IsAdvancedFlyableArea IsAltKeyDown IsBetaBuild",
                "IsCemeterySelectionAvailable IsCharacterNewlyBoosted IsCollisionEnabled IsControlKeyDown IsCpuBound",
                "IsCursorVisible IsDebugBuild IsDemonHunterAvailable IsDrivableArea IsDualWielding IsEuropeanNumbers",
                "IsExpansionTrial IsFalling IsFlyableArea IsFlying IsGuildLeader IsInGuild IsInInstance",
                "IsInJailersTower IsIndoors IsInsane IsItemPreferredArmorType IsJailersTowerLayerTimeLocked IsKeyDown",
                "IsLeftAltKeyDown IsLeftControlKeyDown IsLeftMetaKeyDown IsLeftShiftKeyDown IsLegacyDifficulty",
                "IsLinuxClient IsLoggedIn IsMacClient IsMetaKeyDown IsModifierKeyDown IsMounted IsMouseButtonDown",
                "IsMovieLocal IsMoviePlayable IsMovieReadable IsOnGroundFloorInJailersTower IsOnTournamentRealm",
                "IsOutOfBounds IsOutdoors IsPVPTimerRunning IsPlayerInGuildFromGUID IsPlayerInWorld IsPlayerMoving",
                "IsPublicBuild IsPublicTestClient IsRaidMarkerActive IsRaidMarkerSystemEnabled IsRangedWeapon",
                "IsResting IsRestrictedAccount IsRightAltKeyDown IsRightControlKeyDown IsRightMetaKeyDown",
                "IsRightShiftKeyDown IsShiftKeyDown IsStealthed IsSubmerged IsSwimming IsTargetLoose IsTestBuild",
                "IsThreatWarningEnabled IsTitleKnown IsTrialAccount IsUnitModelReadyForUI IsUsingFixedTimeStep",
                "IsUsingGamepad IsUsingMouse IsVeteranTrialAccount IsWindowsClient IsXPUserDisabled LaunchURL",
                "LoadURLIndex LocalizedClassList Logout MakeModifiers Mixin MouseOverrideCinematicDisable NoPlayTime",
                "NotWhileDeadError NotifyInspect OpeningCinematic OutageDetected PartialPlayTime PickupPlayerMoney",
                "PlaceRaidMarker PlatformIsHandheld PlayerCanTeleport PlayerEffectiveAttackPower",
                "PlayerGetTimerunningSeasonID PlayerIsInCombat PlayerIsPVPInactive PlayerIsSpellTarget",
                "PlayerIsTimerunning PlayerVehicleHasComboPoints PortGraveyard PreloadMovie Quit RandomRoll",
                "ReagentsFromBankAllowed RegionalUniqueNamesEnabled RegisterEventCallback RegisterUnitEventCallback",
                "RemoveRaidTargets RepopMe ReportBug ReportPlayerIsPVPAFK ReportSuggestion RequestTimePlayed",
                "ResetCPUUsage ResetCursor ResetInstances ResistancePercent RespondInstanceLock RestartGx",
                "ResurrectGetOfferer ResurrectHasSickness ResurrectHasTimer RetrieveCorpse RunScript Screenshot",
                "SelectedRealmName SellCursorItem SendSubscriptionInterstitialResponse SetAllowDangerousScripts",
                "SetAllowLowLevelRaid SetAllowRecentAlliesSeeLocation SetAutoDeclineGuildInvites",
                "SetAutoDeclineNeighborhoodInvites SetCemeteryPreference SetConsoleKey SetCurrentTitle SetCursor",
                "SetCursorByMode SetCursorHoveredItem SetCursorHoveredItemTradeItem SetCursorPosition",
                "SetCursorVirtualItem SetDungeonDifficultyID SetErrorCallstackHeight SetEuropeanNumbers",
                "SetInWorldUIVisibility SetLegacyRaidDifficultyID SetLootSpecialization SetPortraitTexture",
                "SetPortraitTextureFromCreatureDisplayID SetPreferredGamepadInteractTarget SetRaidDifficultyID",
                "SetRaidTarget SetTaxiBenchmarkMode SetUIVisibility SetUnitCursorTexture",
                "ShouldDisplayRaidRolesInSocialFrame ShouldDisplayStoryModeTooltipInSocialFrame",
                "ShouldShowExpansionUpgradeBanner ShouldShowIslandsWeeklyPOI ShouldShowSpecialSplashScreen ShowCloak",
                "ShowHelm ShowingCloak ShowingHelm SimulateMouseClick SimulateMouseDown SimulateMouseUp",
                "SimulateMouseWheel SitStandOrDescendStart SplashFrameCanBeShown StartAttack StopAttack StopCinematic",
                "Stuck SupportsClipCursor TargetDirectionEnemy TargetDirectionFinished TargetDirectionFriend",
                "TargetLastEnemy TargetLastFriend TargetLastTarget TargetNearest TargetNearestEnemy",
                "TargetNearestEnemyPlayer TargetNearestFriend TargetNearestFriendPlayer TargetNearestPartyMember",
                "TargetNearestRaidMember TargetPriorityHighlightEnd TargetPriorityHighlightStart TargetToggle",
                "TargetTotem TargetUnit TimeoutResurrect ToggleAnimKitDisplay ToggleCollision ToggleCollisionDisplay",
                "ToggleDebugAIDisplay ToggleGravity TogglePlayerBounds TogglePortals ToggleSelfHighlight ToggleSheath",
                "ToggleSit ToggleTris UIReload UnitAffectingCombat UnitAlliedRaceInfo UnitArmor UnitAttackPower",
                "UnitAttackSpeed UnitBattlePetLevel UnitBattlePetSpeciesID UnitBattlePetType UnitCanAssist",
                "UnitCanAttack UnitCanCooperate UnitCanPetBattle UnitCastingDuration UnitCastingInfo",
                "UnitChannelDuration UnitChannelInfo UnitChromieTimeID UnitClass UnitClassBase UnitClassFromGUID",
                "UnitClassification UnitControllingVehicle UnitCreatureFamily UnitCreatureID UnitCreatureType",
                "UnitDamage UnitDefenseSkill UnitDetailedThreatSituation UnitDistanceSquared UnitEffectiveLevel",
                "UnitEmpoweredChannelDuration UnitEmpoweredStageDurations UnitEmpoweredStagePercentages UnitExists",
                "UnitFactionGroup UnitFullName UnitGUID UnitGetAvailableRoles UnitGetDetailedHealPrediction",
                "UnitGetIncomingHeals UnitGetTotalAbsorbs UnitGetTotalHealAbsorbs UnitGroupRolesAssigned",
                "UnitGroupRolesAssignedEnum UnitHPPerStamina UnitHasEffectivelyTankAura UnitHasLootInteraction",
                "UnitHasMouseoverHighlight UnitHasPowerType UnitHasRelicSlot UnitHasVehiclePlayerFrameUI",
                "UnitHasVehicleUI UnitHealth UnitHealthMax UnitHealthMissing UnitHealthPercent UnitHonor",
                "UnitHonorLevel UnitHonorMax UnitInAnyGroup UnitInBattleground UnitInOtherParty UnitInParty",
                "UnitInPartyIsAI UnitInPartyShard UnitInRaid UnitInRange UnitInSubgroup UnitInVehicle",
                "UnitInVehicleControlSeat UnitInVehicleHidesPetFrame UnitIsAFK UnitIsBattlePet",
                "UnitIsBattlePetCompanion UnitIsBossMob UnitIsCharmed UnitIsConnected UnitIsControlling UnitIsCorpse",
                "UnitIsDND UnitIsDead UnitIsDeadOrGhost UnitIsEnemy UnitIsFeignDeath UnitIsFriend UnitIsGameObject",
                "UnitIsGhost UnitIsGroupAssistant UnitIsGroupLeader UnitIsHumanPlayer UnitIsInInteractRange",
                "UnitIsInMyGuild UnitIsInteractable UnitIsLieutenant UnitIsMercenary UnitIsMinion UnitIsNPCAsPlayer",
                "UnitIsOtherPlayersBattlePet UnitIsOtherPlayersPet UnitIsOwnerOrControllerOfUnit UnitIsPVP",
                "UnitIsPVPFreeForAll UnitIsPVPSanctuary UnitIsPlayer UnitIsPlayerControlledOrGroupMember",
                "UnitIsPossessed UnitIsQuestBoss UnitIsRaidOfficer UnitIsSameServer UnitIsTapDenied UnitIsTrivial",
                "UnitIsUnconscious UnitIsUnit UnitIsVisible UnitIsWildBattlePet UnitLeadsAnyGroup UnitLevel UnitName",
                "UnitNameFromGUID UnitNameUnmodified UnitNameplateShowsWidgetsOnly UnitNumPowerBarTimers UnitOnTaxi",
                "UnitOwnerGUID UnitPVPName UnitPartialPower UnitPercentHealthFromGUID UnitPhaseReason",
                "UnitPlayerControlled UnitPlayerOrPetInParty UnitPlayerOrPetInRaid UnitPosition UnitPower",
                "UnitPowerBarID UnitPowerBarTimerInfo UnitPowerDisplayMod UnitPowerMax UnitPowerMissing",
                "UnitPowerPercent UnitPowerType UnitPvpClassification UnitQuestTrivialLevelRange",
                "UnitQuestTrivialLevelRangeScaling UnitRace UnitRangedAttackPower UnitRangedDamage UnitReaction",
                "UnitRealmRelationship UnitResistance UnitSelectionColor UnitSelectionType UnitSetRole",
                "UnitSetRoleEnum UnitSex UnitSexBase UnitShouldDisplayName UnitShouldDisplaySpellTargetName",
                "UnitSpellHaste UnitSpellTargetClass UnitSpellTargetName UnitStagger UnitStat UnitSwitchToVehicleSeat",
                "UnitTargetsVehicleInRaidUI UnitThreatLeadSituation UnitThreatPercentageOfLead UnitThreatSituation",
                "UnitTokenFromGUID UnitTreatAsPlayerForDisplay UnitTrialBankedLevels UnitTrialXP UnitUsesAmmo",
                "UnitUsingVehicle UnitVehicleSeatCount UnitVehicleSeatInfo UnitVehicleSkin UnitWeaponAttackPower",
                "UnitWidgetSet UnitXP UnitXPMax UnregisterEventCallback UnregisterUnitEventCallback",
                "UpdateAddOnCPUUsage UpdateAddOnMemoryUsage UpdateWindow WorldLootObjectExists canaccessallvalues",
                "canaccesssecrets canaccesstable canaccessvalue debugprofilestart debugprofilestop dropsecretaccess",
                "dumpobject hasanysecretvalues issecrettable issecretvalue mapvalues scrub scrubsecretvalues",
                "secretunwrap secretwrap securecallmethod securecopy settablesecurity",
            },
        ["C_AccountInfo"] =
            {
                "GetIDFromBattleNetAccountGUID IsGUIDBattleNetAccountType IsGUIDRelatedToLocalAccount",
            },
        ["C_AccountStore"] =
            {
                "BeginPurchase GetCategories GetCategoryInfo GetCategoryItems GetCurrencyAvailable",
                "GetCurrencyIDForStore GetCurrencyInfo GetItemInfo GetStoreFrontState RefundItem",
                "RequestStoreFrontInfoUpdate",
            },
        ["C_AchievementInfo"] =
            {
                "AreGuildAchievementsEnabled GetRewardItemID GetSupercedingAchievements IsGuildAchievement",
                "IsValidAchievement SetPortraitTexture",
            },
        ["C_AchievementTelemetry"] =
            {
                "LinkAchievementInClub LinkAchievementInWhisper ShowAchievements",
            },
        ["C_ActionBar"] =
            {
                "EnableActionRangeCheck FindAssistedCombatActionButtons FindFlyoutActionButtons FindPetActionButtons",
                "FindSpellActionButtons ForceUpdateAction GetActionAutocast GetActionBarPage GetActionChargeDuration",
                "GetActionCharges GetActionCooldown GetActionCooldownDuration GetActionDisplayCount",
                "GetActionLossOfControlCooldownDuration GetActionLossOfControlCooldownInfo GetActionText",
                "GetActionTexture GetActionUseCount GetBonusBarIndex GetBonusBarIndexForSlot GetBonusBarOffset",
                "GetExtraBarIndex GetItemActionOnEquipSpellID GetMultiCastBarIndex GetOverrideBarIndex",
                "GetOverrideBarSkin GetPetActionPetBarIndices GetProfessionQuality GetProfessionQualityInfo GetSpell",
                "GetTempShapeshiftBarIndex GetVehicleBarIndex HasAction HasAssistedCombatActionButtons",
                "HasBonusActionBar HasExtraActionBar HasFlyoutActionButtons HasOverrideActionBar HasPetActionButtons",
                "HasPetActionPetBarIndices HasRangeRequirements HasSpellActionButtons HasTempShapeshiftActionBar",
                "HasVehicleActionBar IsActionInRange IsAssistedCombatAction IsAttackAction IsAutoCastPetAction",
                "IsAutoRepeatAction IsConsumableAction IsCurrentAction IsEnabledAutoCastPetAction IsEquippedAction",
                "IsEquippedGearOutfitAction IsHarmfulAction IsHelpfulAction IsHighestSpellRank IsInterruptAction",
                "IsItemAction IsMacroActionWithShowTooltip IsOnBarOrSpecialBar IsPossessBarVisible IsStackableAction",
                "IsUsableAction PutActionInSlot RegisterActionUIButton SetActionBarPage",
                "ShouldOverrideBarShowHealthBar ShouldOverrideBarShowManaBar ShouldShowKeyring",
                "ToggleAutoCastPetAction UnregisterActionUIButton UsesActionText",
            },
        ["C_AddOnProfiler"] =
            {
                "AddMeasuredCallEvent AddPerformanceMessageShown CheckForPerformanceMessage GetAddOnMetric",
                "GetApplicationMetric GetOverallMetric GetTicksPerSecond GetTopKAddOnsForMetric IsEnabled MeasureCall",
            },
        ["C_AddOns"] =
            {
                "DisableAddOn DisableAllAddOns DoesAddOnExist DoesAddOnHaveLoadError EnableAddOn EnableAllAddOns",
                "GetAddOnDependencies GetAddOnEnableState GetAddOnInfo GetAddOnInterfaceVersion GetAddOnLocalTable",
                "GetAddOnMetadata GetAddOnName GetAddOnNotes GetAddOnOptionalDependencies GetAddOnSecurity",
                "GetAddOnTitle GetNumAddOns GetScriptsDisallowedForBeta IsAddOnDefaultEnabled IsAddOnLoadOnDemand",
                "IsAddOnLoadable IsAddOnLoaded IsAddonVersionCheckEnabled LoadAddOn ResetAddOns ResetDisabledAddOns",
                "SaveAddOns SetAddonVersionCheck",
            },
        ["C_AdventureMap"] =
            {
                "GetAdventureMapTextureKit GetNumMapInsets GetNumQuestOffers GetNumZoneChoices GetQuestPortraitInfo",
            },
        ["C_AlliedRaces"] =
            {
                "GetAllRacialAbilitiesFromID GetRaceInfoByID",
            },
        ["C_AnimaDiversion"] =
            {
                "CloseUI GetAnimaDiversionNodes GetOriginPosition GetReinforceProgress GetTextureKit",
                "OpenAnimaDiversionUI SelectAnimaNode",
            },
        ["C_ArdenwealdGardening"] =
            {
                "GetGardenData IsGardenAccessible",
            },
        ["C_AreaPoiInfo"] =
            {
                "GetAreaPOIForMap GetAreaPOIInfo GetAreaPOISecondsLeft GetDelvesForMap GetDragonridingRacesForMap",
                "GetEventsForMap GetQuestHubsForMap IsAreaPOITimed",
            },
        ["C_ArtifactUI"] =
            {
                "AddPower ApplyCursorRelicToSlot CanApplyArtifactRelic CanApplyCursorRelicToSlot",
                "CanApplyRelicItemIDToEquippedArtifactSlot CanApplyRelicItemIDToSlot CheckRespecNPC Clear",
                "ClearForgeCamera ConfirmRespec DoesEquippedArtifactHaveAnyRelicsSlotted GetAppearanceInfo",
                "GetAppearanceInfoByID GetAppearanceSetInfo GetArtifactArtInfo GetArtifactInfo GetArtifactItemID",
                "GetArtifactTier GetArtifactXPRewardTargetInfo GetCostForPointAtRank GetEquippedArtifactArtInfo",
                "GetEquippedArtifactInfo GetEquippedArtifactItemID GetEquippedArtifactNumRelicSlots",
                "GetEquippedArtifactRelicInfo GetEquippedRelicLockedReason GetForgeRotation",
                "GetItemLevelIncreaseProvidedByRelic GetMetaPowerInfo GetNumAppearanceSets GetNumObtainedArtifacts",
                "GetNumRelicSlots GetPointsRemaining GetPowerHyperlink GetPowerInfo GetPowerLinks GetPowers",
                "GetPowersAffectedByRelic GetPowersAffectedByRelicItemLink GetPreviewAppearance GetRelicInfo",
                "GetRelicInfoByItemID GetRelicLockedReason GetRelicSlotType GetRespecArtifactArtInfo",
                "GetRespecArtifactInfo GetRespecCost GetTotalPowerCost GetTotalPurchasedRanks IsArtifactDisabled",
                "IsArtifactItem IsAtForge IsEquippedArtifactDisabled IsEquippedArtifactMaxed IsMaxedByRulesOrEffect",
                "IsPowerKnown IsViewedArtifactEquipped SetAppearance SetForgeCamera SetForgeRotation",
                "SetPreviewAppearance ShouldSuppressForgeRotation",
            },
        ["C_AssistedCombat"] =
            {
                "GetActionSpell GetNextCastSpell GetRotationSpells IsAvailable",
            },
        ["C_AuctionHouse"] =
            {
                "CalculateCommodityDeposit CalculateItemDeposit CanCancelAuction CancelAuction",
                "CancelCommoditiesPurchase CancelSell CloseAuctionHouse ConfirmCommoditiesPurchase",
                "ConfirmPostCommodity ConfirmPostItem FavoritesAreAvailable GetAuctionInfoByID",
                "GetAuctionItemSubClasses GetAvailablePostCount GetBidInfo GetBidType GetBids GetBrowseResults",
                "GetCancelCost GetCommoditySearchResultInfo GetCommoditySearchResultsQuantity GetExtraBrowseInfo",
                "GetFilterGroups GetItemCommodityStatus GetItemKeyFromItem GetItemKeyInfo GetItemKeyRequiredLevel",
                "GetItemKeySampleLink GetItemSearchResultInfo GetItemSearchResultsQuantity GetMaxBidItemBid",
                "GetMaxBidItemBuyout GetMaxCommoditySearchResultPrice GetMaxItemSearchResultBid",
                "GetMaxItemSearchResultBuyout GetMaxOwnedAuctionBid GetMaxOwnedAuctionBuyout GetNumBidTypes",
                "GetNumBids GetNumCommoditySearchResults GetNumItemSearchResults GetNumOwnedAuctionTypes",
                "GetNumOwnedAuctions GetNumReplicateItems GetOwnedAuctionInfo GetOwnedAuctionType GetOwnedAuctions",
                "GetQuoteDurationRemaining GetReplicateItemBattlePetInfo GetReplicateItemInfo GetReplicateItemLink",
                "GetReplicateItemTimeLeft GetTimeLeftBandInfo HasFavorites HasFullBidResults HasFullBrowseResults",
                "HasFullCommoditySearchResults HasFullItemSearchResults HasFullOwnedAuctionResults HasMaxFavorites",
                "HasSearchResults IsFavoriteItem IsSellItemValid IsThrottledMessageSystemReady MakeItemKey PlaceBid",
                "PostCommodity PostItem QueryBids QueryOwnedAuctions RefreshCommoditySearchResults",
                "RefreshItemSearchResults ReplicateItems RequestMoreBrowseResults RequestMoreCommoditySearchResults",
                "RequestMoreItemSearchResults RequestOwnedAuctionBidderInfo SearchForFavorites SearchForItemKeys",
                "SendBrowseQuery SendSearchQuery SendSellSearchQuery SetFavoriteItem ShouldAutoPopulatePrice",
                "StartCommoditiesPurchase SupportsCopperValues",
            },
        ["C_AuraContainerUtil"] =
            {
                "ProcessAuraTooltipBackdropOptions ProcessAuraTooltipNineSliceOptions",
                "ProcessAuraTooltipTextureSliceOptions ProcessCustomAuraButtonApplicationBarOptions",
                "ProcessCustomAuraButtonApplicationCountOptions ProcessCustomAuraButtonCasterNameOptions",
                "ProcessCustomAuraButtonDispelTypeTextOptions ProcessCustomAuraButtonDispelTypeTextureOptions",
                "ProcessCustomAuraButtonDurationBarOptions ProcessCustomAuraButtonDurationTextOptions",
            },
        ["C_AutoComplete"] =
            {
                "GetAutoCompletePresenceID GetAutoCompleteRealms GetAutoCompleteResults IsRecognizedName",
            },
        ["C_AutoLoot"] =
            {
                "SetUseAutoLootToggle",
            },
        ["C_AzeriteEmpoweredItem"] =
            {
                "CanSelectPower ConfirmAzeriteEmpoweredItemRespec GetAllTierInfo GetAllTierInfoByItemID",
                "GetAzeriteEmpoweredItemRespecCost GetPowerInfo GetPowerText GetSpecsForPower HasAnyUnselectedPowers",
                "HasBeenViewed IsAzeriteEmpoweredItem IsAzeriteEmpoweredItemByID IsAzeritePreviewSourceDisplayable",
                "IsHeartOfAzerothEquipped IsPowerAvailableForSpec IsPowerSelected SelectPower SetHasBeenViewed",
            },
        ["C_AzeriteEssence"] =
            {
                "ActivateEssence CanActivateEssence CanDeactivateEssence CanOpenUI ClearPendingActivationEssence",
                "CloseForge GetEssenceHyperlink GetEssenceInfo GetEssences GetMilestoneEssence GetMilestoneInfo",
                "GetMilestoneSpell GetMilestones GetNumUnlockedEssences GetNumUsableEssences",
                "GetPendingActivationEssence HasNeverActivatedAnyEssences HasPendingActivationEssence IsAtForge",
                "SetPendingActivationEssence UnlockMilestone",
            },
        ["C_AzeriteItem"] =
            {
                "FindActiveAzeriteItem GetAzeriteItemXPInfo GetPowerLevel GetUnlimitedPowerLevel HasActiveAzeriteItem",
                "IsAzeriteItem IsAzeriteItemAtMaxLevel IsAzeriteItemByID IsAzeriteItemEnabled",
                "IsUnlimitedLevelingUnlocked",
            },
        ["C_Bank"] =
            {
                "AreAnyBankTypesViewable AutoDepositItemsIntoBank BankBagTypeAndIDToInvSlot CanDepositMoney",
                "CanPurchaseBankTab CanUseBank CanViewBank CanWithdrawMoney CloseBankFrame DepositMoney",
                "DoesBankTypeSupportAutoDeposit DoesBankTypeSupportMoneyTransfer FetchBankLockedReason",
                "FetchDepositedMoney FetchMaxNumBankTabs FetchNextPurchasableBankTabData FetchNumPurchasedBankTabs",
                "FetchPurchasedBankTabData FetchPurchasedBankTabIDs FetchViewableBankTypes HasMaxBankTabs",
                "IsItemAllowedInBankType PurchaseBankTab ShouldUsePlayerBagsInBank UpdateBankTabSettings",
                "WithdrawMoney",
            },
        ["C_BarberShop"] =
            {
                "ApplyCustomizationChoices Cancel ClearPreviewChoices GetAvailableCustomizations GetCurrentCameraZoom",
                "GetCurrentCharacterData GetCurrentCost GetViewingChrModel HasAlteredForm HasAnyChanges",
                "HasCustomizationFeature IsViewingAlteredForm MarkCustomizationChoiceAsSeen",
                "MarkCustomizationOptionAsSeen PreviewCustomizationChoice RandomizeCustomizationChoices",
                "ResetCameraRotation ResetCustomizationChoices RotateCamera SaveSeenChoices SetCameraDistanceOffset",
                "SetCameraZoomLevel SetCustomizationChoice SetModelDressState SetSelectedSex SetViewingAlteredForm",
                "SetViewingChrModel SetViewingShapeshiftForm ZoomCamera",
            },
        ["C_BarberShopInternal"] =
            {
                "SetQAMode",
            },
        ["C_BattleNet"] =
            {
                "AreFriendTagsEnabled AreHighResTexturesInstalled AreRealIDFriendsEnabled",
                "AreTitleFriendCustomNamesEnabled AreTitleFriendsEnabled BNCheckBattleTagInviteToRecentAlly",
                "BNCheckTitleFriendInviteToUnit CanToggleHighResTexturesWithoutClientReload GetAccountInfoByGUID",
                "GetAccountInfoByID GetCustomTitleFriendName GetDefaultTitleWhisperTarget GetFriendAccountInfo",
                "GetFriendGameAccountInfo GetFriendInviteInfo GetFriendLevelFromInviteText GetFriendNumGameAccounts",
                "GetGameAccountInfoByGUID GetGameAccountInfoByID InstallHighResTextures InviteFriend",
                "IsBattleNetFriendsListEnabled IsBattleNetFriendsListSupported IsFriendTagSupportedForCurrentGameType",
                "IsGameAccountOnSameRealm SearchFriends SendGameData SendTitleFriendInviteByName",
                "SendVerifiedBattleNetFriendInvite SendWhisper SetAFK SetAppearOffline SetBlocked SetCustomMessage",
                "SetCustomTitleFriendName SetDND SetFriendTags",
            },
        ["C_BehavioralMessaging"] =
            {
                "SendNotificationReceipt",
            },
        ["C_BlizzCon2026"] =
            {
                "GetExperience IsActive IsColdSwapFeatureEnabled SetExperience",
            },
        ["C_Browser"] =
            {
                "CloseFullscreenBrowser",
            },
        ["C_CVar"] =
            {
                "AreCVarsLoaded GetCVar GetCVarBitfield GetCVarBool GetCVarDefault GetCVarInfo RegisterCVar",
                "RemoveTempCVar ResetTestCVars SetCVar SetCVarBitfield SetTempCVar",
            },
        ["C_Calendar"] =
            {
                "AddEvent AreNamesReady CanAddEvent CanSendInvite CloseEvent ContextMenuEventCanComplain",
                "ContextMenuEventCanEdit ContextMenuEventCanRemove ContextMenuEventClipboard ContextMenuEventCopy",
                "ContextMenuEventGetCalendarType ContextMenuEventPaste ContextMenuEventRemove ContextMenuEventSignUp",
                "ContextMenuGetEventIndex ContextMenuInviteAvailable ContextMenuInviteDecline ContextMenuInviteRemove",
                "ContextMenuInviteTentative ContextMenuSelectEvent CreateCommunitySignUpEvent",
                "CreateGuildAnnouncementEvent CreateGuildSignUpEvent CreatePlayerEvent EventAvailable EventCanEdit",
                "EventClearAutoApprove EventClearLocked EventClearModerator EventDecline EventGetCalendarType",
                "EventGetClubId EventGetInvite EventGetInviteResponseTime EventGetInviteSortCriterion",
                "EventGetSelectedInvite EventGetStatusOptions EventGetTextures EventGetTypes",
                "EventGetTypesDisplayOrdered EventHasPendingInvite EventHaveSettingsChanged EventInvite",
                "EventRemoveInvite EventRemoveInviteByGuid EventSelectInvite EventSetAutoApprove EventSetClubId",
                "EventSetDate EventSetDescription EventSetInviteStatus EventSetLocked EventSetModerator",
                "EventSetTextureID EventSetTime EventSetTitle EventSetType EventSignUp EventSortInvites",
                "EventTentative GetClubCalendarEvents GetDayEvent GetDefaultGuildFilter GetEventIndex",
                "GetEventIndexInfo GetEventInfo GetFirstPendingInvite GetGuildEventInfo GetGuildEventSelectionInfo",
                "GetHolidayInfo GetMaxCreateDate GetMinDate GetMonthInfo GetNextClubId GetNumDayEvents",
                "GetNumGuildEvents GetNumInvites GetNumPendingInvites GetRaidInfo IsActionPending IsEventOpen",
                "MassInviteCommunity MassInviteGuild OpenCalendar OpenEvent RemoveEvent SetAbsMonth SetMonth",
                "SetNextClubId UpdateEvent",
            },
        ["C_CampaignInfo"] =
            {
                "GetAvailableCampaigns GetCampaignChapterInfo GetCampaignID GetCampaignInfo GetChapterIDs",
                "GetCurrentChapterID GetFailureReason GetState IsCampaignQuest SortAsNormalQuest",
            },
        ["C_CatalogShop"] =
            {
                "BulkPurchaseProducts BulkRefundDecors CloseCatalogShopInteraction ConfirmHousingPurchase",
                "FindBestCurrencyProductForNeededAmount GetAvailableCategoryIDs GetAvailableTransmogRaceInfos",
                "GetCatalogShopProductDisplayInfo GetCategoryInfo GetCategorySectionInfo GetFailureInfo",
                "GetFirstCategoryByProductID GetNewProducts GetProductAvailabilityTimeRemainingSecs",
                "GetProductIDsForBundle GetProductIDsForCategory GetProductIDsForCategorySection GetProductInfo",
                "GetProductSortOrder GetRefundableDecors GetSectionIDsForCategory GetSpellVisualInfoForMount",
                "GetVCProductInfos GetVirtualCurrencyBalance HasNewProducts IsProductIncludedInAnyBundle",
                "IsShop2Enabled OnLegalDisclaimerClicked OnLegalPersonalizedOptOutClicked",
                "OpenCatalogShopInteractionFromHouse OpenCatalogShopInteractionFromShop ProductDisplayedTelemetry",
                "ProductSelectedTelemetry PurchaseProduct RefreshRefundableDecors RefreshVirtualCurrencyBalance",
                "ShouldShowHousingWarning StartHousingVCPurchaseConfirmation",
            },
        ["C_ChallengeMode"] =
            {
                "CanUseKeystoneInCurrentMap ClearKeystone CloseKeystoneFrame GetActiveChallengeMapID",
                "GetActiveKeystoneInfo GetAffixInfo GetChallengeCompletionInfo GetDeathCount",
                "GetDungeonScoreRarityColor GetGuildLeaders GetKeystoneLevelRarityColor",
                "GetLeaverPenaltyWarningTimeLeft GetMapScoreInfo GetMapTable GetMapUIInfo GetOverallDungeonScore",
                "GetPowerLevelDamageHealthMod GetSlottedKeystoneInfo GetSpecificDungeonOverallScoreRarityColor",
                "GetSpecificDungeonScoreRarityColor GetStartTime HasSlottedKeystone IsChallengeModeActive",
                "IsChallengeModeResettable RemoveKeystone RequestLeaders Reset SlotKeystone StartChallengeMode",
            },
        ["C_ChatBubbles"] =
            {
                "GetAllChatBubbles",
            },
        ["C_ChatInfo"] =
            {
                "AreOutgoingAddonChatMessagesRestricted CanPlayerSpeakLanguage CancelEmote DropCautionaryChatMessage",
                "GetChannelInfoFromIdentifier GetChannelRosterInfo GetChannelRuleset GetChannelRulesetForChannelID",
                "GetChannelShortcut GetChannelShortcutForChannelID GetChatLineSenderGUID GetChatLineSenderName",
                "GetChatLineText GetChatTypeName GetClubStreamIDs GetColorForChatType GetGeneralChannelID",
                "GetGeneralChannelLocalID GetMentorChannelID GetNumActiveChannels GetNumReservedChatWindows",
                "GetRegisteredAddonMessagePrefixes InChatMessagingLockdown IsAddonMessagePrefixRegistered",
                "IsChannelRegional IsChannelRegionalForChannelID IsChatLineCensored IsLoggingChat IsLoggingCombat",
                "IsPartyChannelType IsRegionalServiceAvailable IsTimerunningPlayer IsValidChatLine",
                "IsValidCombatFilterName PerformEmote RegisterAddonMessagePrefix ReplaceIconAndGroupExpressions",
                "RequestCanLocalWhisperTarget ResetDefaultZoneChannels SendAddonMessage SendAddonMessageLogged",
                "SendCautionaryChatMessage SendChatMessage SwapChatChannelsByChannelIndex UncensorChatLine",
            },
        ["C_ChromieTime"] =
            {
                "CloseUI GetChromieTimeExpansionOption GetChromieTimeExpansionOptions SelectChromieTimeOption",
            },
        ["C_CinematicList"] =
            {
                "GetUICinematicList",
            },
        ["C_ClassColor"] =
            {
                "GetClassColor",
            },
        ["C_ClassTalents"] =
            {
                "CanChangeTalents CanCreateNewConfig CanEditTalents CommitConfig DeleteConfig GetActiveConfigID",
                "GetActiveHeroTalentSpec GetConfigIDsBySpecID GetHasStarterBuild GetHeroTalentSpecsForClassSpec",
                "GetLastSelectedSavedConfigID GetNextStarterBuildPurchase GetStarterBuildActive GetTraitTreeForSpec",
                "HasUnspentHeroTalentPoints HasUnspentTalentPoints ImportLoadout InitializeViewLoadout",
                "IsConfigPopulated LoadConfig RenameConfig RequestNewConfig SaveConfig SetStarterBuildActive",
                "SetUsesSharedActionBars SwitchToLoadoutByIndex SwitchToLoadoutByName SwitchToSpecializationByIndex",
                "SwitchToSpecializationByName UpdateLastSelectedSavedConfigID ViewLoadout",
            },
        ["C_ClickBindings"] =
            {
                "CanSpellBeClickBound ExecuteBinding GetBindingType GetEffectiveInteractionButton GetProfileInfo",
                "GetTutorialShown ResetCurrentProfile SetProfileByInfo SetTutorialShown",
            },
        ["C_ClientScene"] =
            {
                "IsSceneTypeActive",
            },
        ["C_Club"] =
            {
                "AcceptInvitation AddClubStreamChatChannel AdvanceStreamViewMarker AreMembersReady AssignMemberRole",
                "CanResolvePlayerLocationFromClubMessageData ClearAutoAdvanceStreamViewMarker",
                "ClearClubPresenceSubscription CompareBattleNetDisplayName CreateClub CreateStream CreateTicket",
                "DeclineInvitation DestroyClub DestroyMessage DestroyStream DestroyTicket",
                "DoesAnyCommunityHaveUnreadMessages DoesCommunityHaveMembersOfTheOppositeFaction EditClub EditMessage",
                "EditStream Flush FocusCommunityStreams FocusMembers FocusStream GetAssignableRoles GetAvatarIdList",
                "GetClubCapacity GetClubInfo GetClubLimits GetClubMembers GetClubPrivileges",
                "GetClubStreamNotificationSettings GetCommunityNameResultText GetGuildClubId",
                "GetInfoFromLastCommunityChatLine GetInvitationCandidates GetInvitationInfo GetInvitationsForClub",
                "GetInvitationsForSelf GetLastTicketResponse GetMemberInfo GetMemberInfoForSelf GetMessageInfo",
                "GetMessageRanges GetMessagesBefore GetMessagesInRange GetStreamInfo GetStreamViewMarker GetStreams",
                "GetSubscribedClubs GetTickets IsAccountMuted IsBeginningOfStream IsEnabled IsRestricted",
                "IsSubscribedToStream KickMember LeaveClub RedeemTicket RequestInvitationsForClub",
                "RequestMoreMessagesBefore RequestTicket RequestTickets RevokeInvitation SendBattleTagFriendRequest",
                "SendCharacterInvitation SendInvitation SendMessage SendTitleFriendRequest",
                "SetAutoAdvanceStreamViewMarker SetAvatarTexture SetClubMemberNote SetClubPresenceSubscription",
                "SetClubStreamNotificationSettings SetCommunityID SetFavorite SetSocialQueueingEnabled",
                "ShouldAllowClubType UnfocusAllStreams UnfocusMembers UnfocusStream ValidateText",
            },
        ["C_ClubFinder"] =
            {
                "ApplicantAcceptClubInvite ApplicantDeclineClubInvite CancelMembershipRequest",
                "CheckAllPlayerApplicantSettings ClearAllFinderCache ClearClubApplicantsCache",
                "ClearClubFinderPostingsCache DoesPlayerBelongToClubFromClubGUID GetClubFinderDisableReason",
                "GetClubRecruitmentSettings GetClubTypeFromFinderGUID GetFocusIndexFromFlag",
                "GetPlayerApplicantLocaleFlags GetPlayerApplicantSettings GetPlayerClubApplicationStatus",
                "GetPlayerSettingsFocusFlagsSelectedCount GetPostingIDFromClubFinderGUID",
                "GetRecruitingClubInfoFromClubID GetRecruitingClubInfoFromFinderGUID GetStatusOfPostingFromClubId",
                "GetTotalMatchingCommunityListSize GetTotalMatchingGuildListSize HasAlreadyAppliedToLinkedPosting",
                "HasPostingBeenDelisted IsCommunityFinderEnabled IsEnabled IsListingEnabledFromFlags IsPostingBanned",
                "IsValidSearchString LookupClubPostingFromClubFinderGUID PlayerGetClubInvitationList",
                "PlayerRequestPendingClubsList PlayerReturnPendingCommunitiesList PlayerReturnPendingGuildsList",
                "PostClub RequestApplicantList RequestClubsList RequestMembershipToClub RequestNextCommunityPage",
                "RequestNextGuildPage RequestPostingInformationFromClubId RequestSubscribedClubPostingIDs",
                "ResetClubPostingMapCache RespondToApplicant ReturnClubApplicantList ReturnMatchingCommunityList",
                "ReturnMatchingGuildList ReturnPendingClubApplicantList SendChatWhisper SetAllRecruitmentSettings",
                "SetPlayerApplicantLocaleFlags SetPlayerApplicantSettings SetRecruitmentLocale SetRecruitmentSettings",
                "ShouldShowClubFinder",
            },
        ["C_ColorOverrides"] =
            {
                "ClearColorOverrides GetColorForQuality GetColorOverrideInfo GetDefaultColorForQuality",
                "RemoveColorOverride SetColorOverride",
            },
        ["C_ColorUtil"] =
            {
                "ConvertHSLToHSV ConvertHSVToHSL ConvertHSVToRGB ConvertRGBToHSV GenerateTextColorCode",
                "WrapTextInColor WrapTextInColorCode",
            },
        ["C_CombatAudioAlert"] =
            {
                "AddToKnownTargetingList GetCategoryVoice GetCategoryVolume GetFormatSetting GetSpeakerSpeed",
                "GetSpecSetting GetThrottle IsEnabled RemoveFromKnownTargetingList SetCategoryVoice SetCategoryVolume",
                "SetFormatSetting SetSpeakerSpeed SetSpecSetting SetThrottle SpeakText",
            },
        ["C_CombatLog"] =
            {
                "ApplyFilterSettings AreFilteredEventsEnabled ClearEntries DoesObjectMatchFilter",
                "GetEntryRetentionTime GetMessageLimit IsCombatLogRestricted RefilterEntries SetEntryRetentionTime",
                "SetFilteredEventsEnabled SetMessageLimit",
            },
        ["C_CombatLogInternal"] =
            {
                "GetCurrentEventInfo",
            },
        ["C_CombatLogSecure"] =
            {
                "AddEventFilter ClearEventFilters CreateCombatLogMessage GetCurrentEntryInfo GetCurrentEventInfo",
                "GetEntryCount SeekToNewestEntry SeekToPreviousEntry ShouldShowCurrentEntry",
            },
        ["C_CombatText"] =
            {
                "GetActiveUnit GetCurrentEventInfo SetActiveUnit",
            },
        ["C_Commentator"] =
            {
                "AddPlayerOverrideName AddTrackedDefensiveAuras AddTrackedOffensiveAuras AreTeamsSwapped",
                "AssignPlayerToTeam AssignPlayersToTeam AssignPlayersToTeamInCurrentInstance CanUseCommentatorCheats",
                "ClearCameraTarget ClearFollowTarget ClearLookAtTarget EnterInstance ExitInstance FindSpectatedUnit",
                "FindTeamNameInCurrentInstance FindTeamNameInDirectory FlushCommentatorHistory FollowPlayer",
                "FollowUnit ForceFollowTransition GetAdditionalCameraWeight GetAdditionalCameraWeightByToken",
                "GetAllPlayerOverrideNames GetCamera GetCameraCollision GetCameraPosition GetCombatEventInfo",
                "GetCommentatorHistory GetCommentatorMatchDataState GetCurrentMapID GetDampeningPercent",
                "GetDistanceBeforeForcedHorizontalConvergence GetDurationToForceHorizontalConvergence",
                "GetExcludeDistance GetHardlockWeight GetHorizontalAngleThresholdToSmooth GetIndirectSpellID",
                "GetInstanceInfo GetLookAtLerpAmount GetMapInfo GetMatchDuration GetMaxNumPlayersPerTeam",
                "GetMaxNumTeams GetMode GetMsToHoldForHorizontalMovement GetMsToHoldForVerticalMovement",
                "GetMsToSmoothHorizontalChange GetMsToSmoothVerticalChange GetNumMaps GetNumPlayers GetOrCreateSeries",
                "GetPlayerAuraInfo GetPlayerAuraInfoByUnit GetPlayerCooldownInfo GetPlayerCooldownInfoByUnit",
                "GetPlayerCrowdControlInfo GetPlayerCrowdControlInfoByUnit GetPlayerData GetPlayerFlagInfo",
                "GetPlayerFlagInfoByUnit GetPlayerItemCooldownInfo GetPlayerItemCooldownInfoByUnit",
                "GetPlayerOverrideName GetPlayerSpellCharges GetPlayerSpellChargesByUnit GetPositionLerpAmount",
                "GetSmoothFollowTransitioning GetSoftlockWeight GetSpeedFactor GetStartLocation GetTeamColor",
                "GetTeamColorByUnit GetTimeLeftInMatch GetTrackedSpellID GetTrackedSpells GetTrackedSpellsByUnit",
                "GetUnitData GetWargameInfo HasTrackedAuras IsSmartCameraLocked IsSpectating IsTrackedDefensiveAura",
                "IsTrackedOffensiveAura IsTrackedSpell IsTrackedSpellByUnit IsUsingSmartCamera LookAtPlayer",
                "RemoveAllOverrideNames RemovePlayerOverrideName RequestPlayerCooldownInfo ResetFoVTarget",
                "ResetSeriesScores ResetSettings ResetTrackedAuras SendAddonMessage SendAddonMessageLogged",
                "SetAdditionalCameraWeight SetAdditionalCameraWeightByToken SetBlocklistedAuras",
                "SetBlocklistedCooldowns SetBlocklistedItemCooldowns SetCamera SetCameraCollision SetCameraPosition",
                "SetCheatsEnabled SetCommentatorHistory SetDistanceBeforeForcedHorizontalConvergence",
                "SetDurationToForceHorizontalConvergence SetExcludeDistance SetFollowCameraSpeeds SetHardlockWeight",
                "SetHorizontalAngleThresholdToSmooth SetLookAtLerpAmount SetMapAndInstanceIndex SetMouseDisabled",
                "SetMoveSpeed SetMsToHoldForHorizontalMovement SetMsToHoldForVerticalMovement",
                "SetMsToSmoothHorizontalChange SetMsToSmoothVerticalChange SetPositionLerpAmount",
                "SetRequestedDebuffCooldowns SetRequestedDefensiveCooldowns SetRequestedItemCooldowns",
                "SetRequestedOffensiveCooldowns SetSeriesScore SetSeriesScores SetSmartCameraLocked",
                "SetSmoothFollowTransitioning SetSoftlockWeight SetSpeedFactor SetTargetHeightOffset",
                "SetUseSmartCamera SnapCameraLookAtPoint SpellUsesItemCharges StartWargame SwapTeamSides ToggleCheats",
                "UpdateMapInfo UpdatePlayerInfo ZoomIn ZoomIn_Position ZoomOut ZoomOut_Position",
            },
        ["C_ConfigurationWarnings"] =
            {
                "GetConfigurationWarningSeen GetConfigurationWarningString GetConfigurationWarnings",
                "SetConfigurationWarningSeen",
            },
        ["C_ConsoleScriptCollection"] =
            {
                "GetCollectionDataByID GetCollectionDataByTag GetElements GetScriptData",
            },
        ["C_Container"] =
            {
                "CalculateTotalNumberOfFreeBagSlots ContainerIDToInventoryID ContainerRefundItemPurchase",
                "GetBackpackAutosortDisabled GetBackpackSellJunkDisabled GetBagName GetBagSlotFlag",
                "GetBankAutosortDisabled GetContainerFreeSlots GetContainerItemCooldown GetContainerItemDurability",
                "GetContainerItemEquipmentSetInfo GetContainerItemID GetContainerItemInfo GetContainerItemLink",
                "GetContainerItemPurchaseCurrency GetContainerItemPurchaseInfo GetContainerItemPurchaseItem",
                "GetContainerItemQuestInfo GetContainerNumFreeSlots GetContainerNumSlots GetInsertItemsLeftToRight",
                "GetItemCooldown GetMaxArenaCurrency GetSortBagsRightToLeft HasContainerItem IsBattlePayItem",
                "IsContainerFiltered PickupContainerItem PlayerHasHearthstone SetBackpackAutosortDisabled",
                "SetBackpackSellJunkDisabled SetBagPortraitTexture SetBagSlotFlag SetBankAutosortDisabled",
                "SetInsertItemsLeftToRight SetItemSearch SetSortBagsRightToLeft ShowContainerSellCursor",
                "SocketContainerItem SortAccountBankBags SortBags SortBank SortBankBags SplitContainerItem",
                "UseContainerItem UseHearthstone",
            },
        ["C_ContentTracking"] =
            {
                "GetBestMapForTrackable GetCollectableSourceTrackingEnabled GetCollectableSourceTypes",
                "GetCurrentTrackingTarget GetEncounterTrackingInfo GetNextWaypointForTrackable GetObjectiveText",
                "GetTitle GetTrackablesOnMap GetTrackedIDs GetVendorTrackingInfo GetWaypointText IsNavigable",
                "IsTrackable IsTracking StartTracking StopTracking ToggleTracking",
            },
        ["C_ContributionCollector"] =
            {
                "Close Contribute GetActive GetAtlases GetBuffs GetContributionAppearance",
                "GetContributionCollectorsForMap GetContributionResult GetDescription",
                "GetManagedContributionsForCreatureID GetName GetOrderIndex GetRequiredContributionCurrency",
                "GetRequiredContributionItem GetRewardQuestID GetState HasPendingContribution",
                "IsAwaitingRewardQuestData",
            },
        ["C_CooldownViewer"] =
            {
                "GetCooldownViewerCategorySet GetCooldownViewerCooldownInfo GetGroupBuffItems GetLayoutData",
                "GetValidAlertTypes IsCooldownViewerAvailable SetLayoutData",
            },
        ["C_CovenantCallings"] =
            {
                "AreCallingsUnlocked RequestCallings",
            },
        ["C_CovenantPreview"] =
            {
                "CloseFromUI GetCovenantInfoForPlayerChoiceResponseID",
            },
        ["C_CovenantSanctumUI"] =
            {
                "CanAccessReservoir CanDepositAnima DepositAnima EndInteraction GetAnimaInfo GetCurrentTalentTreeID",
                "GetFeatures GetRenownLevel GetRenownLevels GetRenownRewardsForLevel GetSanctumType GetSoulCurrencies",
                "HasMaximumRenown IsPlayerInRenownCatchUpMode IsWeeklyRenownCapped RequestCatchUpState",
            },
        ["C_Covenants"] =
            {
                "GetActiveCovenantID GetCovenantData GetCovenantIDs",
            },
        ["C_CraftingOrders"] =
            {
                "AreOrderNotesDisabled CalculateCraftingOrderPostingFee CanOrderSkillAbility CancelOrder ClaimOrder",
                "CloseCrafterCraftingOrders CloseCustomerCraftingOrders FulfillOrder GetClaimedOrder",
                "GetCrafterBuckets GetCrafterOrders GetCraftingOrderTime GetCustomerCategories GetCustomerOptions",
                "GetCustomerOrders GetDefaultOrdersSkillLine GetMyOrders GetNumFavoriteCustomerOptions",
                "GetOrderClaimInfo GetPersonalOrdersInfo HasFavoriteCustomerOptions IsCustomerOptionFavorited",
                "ListMyOrders OpenCrafterCraftingOrders OpenCustomerCraftingOrders OrderCanBeRecrafted",
                "ParseCustomerOptions PlaceNewOrder RejectOrder ReleaseOrder RequestCrafterOrders",
                "RequestCustomerOrders SetCustomerOptionFavorited ShouldShowCraftingOrderTab SkillLineHasOrders",
                "UpdateIgnoreList",
            },
        ["C_CreatureInfo"] =
            {
                "GetClassInfo GetCreatureFamilyIDs GetCreatureFamilyInfo GetCreatureID GetCreatureTypeIDs",
                "GetCreatureTypeInfo GetFactionInfo GetRaceInfo",
            },
        ["C_CurrencyInfo"] =
            {
                "CanTransferCurrency DoesCurrentFilterRequireAccountCurrencyData DoesWarModeBonusApply",
                "ExpandCurrencyList FetchCurrencyDataFromAccountCharacters FetchCurrencyTransferTransactions",
                "GetAzeriteCurrencyID GetBackpackCurrencyInfo GetBasicCurrencyInfo GetCoinIcon GetCoinText",
                "GetCoinTextureString GetCostToTransferCurrency GetCurrencyContainerInfo GetCurrencyDescription",
                "GetCurrencyFilter GetCurrencyIDFromLink GetCurrencyInfo GetCurrencyInfoFromLink GetCurrencyLink",
                "GetCurrencyListInfo GetCurrencyListLink GetCurrencyListSize GetDragonIslesSuppliesCurrencyID",
                "GetFactionGrantedByCurrency GetMaxTransferableAmountFromQuantity GetPlayerCurrencyCategoryInfo",
                "GetWarResourcesCurrencyID IsAccountCharacterCurrencyDataReady IsAccountTransferableCurrency",
                "IsAccountWideCurrency IsCurrencyContainer IsCurrencyTransferInProgress",
                "IsCurrencyTransferTransactionDataReady PickupCurrency PlayerHasMaxQuantity",
                "PlayerHasMaxWeeklyQuantity RequestCurrencyDataForAccountCharacters",
                "RequestCurrencyFromAccountCharacter SetCurrencyBackpack SetCurrencyBackpackByID SetCurrencyFilter",
                "SetCurrencyUnused",
            },
        ["C_Cursor"] =
            {
                "GetCursorItem",
            },
        ["C_CurveUtil"] =
            {
                "CreateColorCurve CreateCurve EvaluateColorFromBoolean EvaluateColorValueFromBoolean",
                "EvaluateGameCurve",
            },
        ["C_DamageMeter"] =
            {
                "GetAvailableCombatSessions GetCombatSessionFromID GetCombatSessionFromType",
                "GetCombatSessionSourceFromID GetCombatSessionSourceFromType GetSessionDurationSeconds",
                "IsDamageMeterAvailable ResetAllCombatSessions",
            },
        ["C_DateAndTime"] =
            {
                "AdjustTimeByDays AdjustTimeByMinutes AdjustTimeByMonths CompareCalendarTime GetCalendarTimeFromEpoch",
                "GetCurrentCalendarTime GetSecondsUntilDailyReset GetSecondsUntilWeeklyReset GetServerTimeLocal",
                "GetWeeklyResetStartTime IsDayTime",
            },
        ["C_DeathInfo"] =
            {
                "GetCorpseMapPosition GetDeathReleasePosition GetGraveyardsForMap GetSelfResurrectOptions",
                "UseSelfResurrectOption",
            },
        ["C_DeathRecap"] =
            {
                "GetRecapEvents GetRecapLink GetRecapMaxHealth HasRecapEvents",
            },
        ["C_DelvesUI"] =
            {
                "GetActiveDelveTier GetCompanionInfoForActivePlayer GetCreatureDisplayInfoForCompanion GetCurioLink",
                "GetCurioNodeForCompanion GetCurioRarityByTraitCondAccountElementID GetCurrentDelvesSeasonNumber",
                "GetDelveEntranceBackgroundWidgetSetID GetDelveEntranceDescriptionString GetDelveEntranceHeaderString",
                "GetDelveEntranceMapID GetDelveEntranceTiers GetDelveEntranceTitleString",
                "GetDelvesAffixSpellsForSeason GetDelvesFactionForSeason GetDelvesMinRequiredLevel",
                "GetFactionForCompanion GetFlavorNodeForCompanion GetFlavorNodeNameForCompanion",
                "GetLockedTextForCompanion GetModelSceneForCompanion GetPlayerCompanionPDEID GetRoleNodeForCompanion",
                "GetRoleSubtreeForCompanion GetTieredEntranceOptionalAffixTraitTreeID GetTieredEntrancePDEID",
                "GetTieredEntranceType GetTraitTreeForCompanion GetUnseenCuriosBySlotType",
                "GetWorldTierDifficultyForActivePlayer HasActiveDelve HasActiveLFGLair HasActiveLair",
                "IsDelveEntranceTierEnabled IsEligibleForActiveDelveRewards IsInLair IsTraitTreeForCompanion",
                "RequestPartyEligibilityForDelveTiers SaveSeenCuriosBySlotType SelectDelveEntranceTier",
            },
        ["C_Discord"] =
            {
                "Authorize GetDiscordChannelName GetDiscordUserID GetDiscordUserName GetDisplayNameType",
                "GetGuildLinkStatus GetNumDiscordChannels GetNumDiscordServers GetServerLinkableChannels",
                "GetServerName GuildLink GuildUnlink IsEnabled IsGuildChannelLinked IsGuildSettingSet IsUserOAuthed",
                "IsVoiceEnabled RefreshAuth SetGuildSetting UpdateDiscordServers UpdateGuildLobby",
            },
        ["C_DurationUtil"] =
            {
                "CreateDuration CreateDurationTextBinding CreateManualClock",
            },
        ["C_DyeColor"] =
            {
                "GetAllDyeColorCategories GetAllDyeColors GetDyeColorCategoryInfo GetDyeColorInfo GetDyeColorsForItem",
                "GetDyeColorsForItemLocation GetDyeColorsInCategory IsDyeColorOwned",
            },
        ["C_EditMode"] =
            {
                "ConvertLayoutInfoToString ConvertStringToLayoutInfo GetAccountSettings GetEditModeDefaultLayout",
                "GetLayouts IsValidLayoutName OnEditModeExit OnLayoutAdded OnLayoutDeleted SaveLayouts",
                "SetAccountSetting SetActiveLayout",
            },
        ["C_EncodingUtil"] =
            {
                "CompressString DecodeBase64 DecodeHex DecompressString DeserializeCBOR DeserializeJSON EncodeBase64",
                "EncodeHex SerializeCBOR SerializeJSON",
            },
        ["C_EncounterEvents"] =
            {
                "GetEventColor GetEventInfo GetEventList GetEventSound HasEventInfo PlayEventSound SetEventColor",
                "SetEventSound",
            },
        ["C_EncounterJournal"] =
            {
                "GetBaseDifficultyID GetDungeonEntrancesForMap GetEncounterJournalLink GetEncountersOnMap",
                "GetInstanceForGameMap GetLootInfo GetLootInfoByIndex GetSectionIconFlags GetSectionInfo",
                "GetSlotFilter InitalizeSelectedTier InstanceHasDifficultyID InstanceHasLoot IsEncounterComplete",
                "OnClose OnOpen ResetSlotFilter SetPreviewMythicPlusLevel SetPreviewPvpTier SetSlotFilter SetTab",
                "StartArathiRPE",
            },
        ["C_EncounterTimeline"] =
            {
                "AddEditModeEvents AddScriptEvent CancelAllScriptEvents CancelEditModeEvents CancelScriptEvent",
                "FinishScriptEvent GetCurrentTime GetEventColor GetEventCountBySource GetEventHighlightTime",
                "GetEventInfo GetEventList GetEventState GetEventTimeElapsed GetEventTimeRemaining GetEventTimer",
                "GetEventTrack GetSortedEventList GetTrackInfo GetTrackList GetTrackMaxEventDuration GetTrackType",
                "GetViewType HasActiveEvents HasAnyEvents HasPausedEvents HasVisibleEvents IsEventBlocked",
                "IsFeatureAvailable IsFeatureEnabled PauseScriptEvent ResumeScriptEvent SetEventIconTextures",
                "SetViewType",
            },
        ["C_EncounterWarnings"] =
            {
                "GetColorForSeverity GetEditModeWarningInfo GetPlayCustomSoundsWhenHidden GetSoundKitForSeverity",
                "GetWarningsShown IsFeatureAvailable IsFeatureEnabled PlaySound SetPlayCustomSoundsWhenHidden",
                "SetWarningsShown",
            },
        ["C_EndOfMatchUI"] =
            {
                "GetEndOfMatchDetails",
            },
        ["C_EquipmentSet"] =
            {
                "AssignSpecToEquipmentSet CanUseEquipmentSets ClearIgnoredSlotsForSave CreateEquipmentSet",
                "DeleteEquipmentSet EquipmentSetContainsLockedItems GetEquipmentSetAssignedSpec",
                "GetEquipmentSetForSpec GetEquipmentSetID GetEquipmentSetIDs GetEquipmentSetInfo GetIgnoredSlots",
                "GetItemIDs GetItemLocations GetNumEquipmentSets IgnoreSlotForSave IsSlotIgnoredForSave",
                "ModifyEquipmentSet PickupEquipmentSet SaveEquipmentSet UnassignEquipmentSetSpec UnignoreSlotForSave",
                "UseEquipmentSet",
            },
        ["C_EventScheduler"] =
            {
                "CanShowEvents ClearReminder GetActiveContinentName GetEventUiMapID GetEventZoneName GetOngoingEvents",
                "GetScheduledEvents HasData HasSavedReminders RequestEvents SetReminder",
            },
        ["C_EventToastManager"] =
            {
                "GetLevelUpDisplayToastsFromLevel GetNextToastToDisplay RemoveCurrentToast",
            },
        ["C_EventUtils"] =
            {
                "IsCallbackEvent IsEventValid",
            },
        ["C_ExpansionTrial"] =
            {
                "OnTrialLevelUpDialogClicked OnTrialLevelUpDialogShown",
            },
        ["C_ExternalEventURL"] =
            {
                "CanShow HasURL IsNew LaunchURL",
            },
        ["C_Flyout"] =
            {
                "FlyoutHasSpell GetFlyoutID GetFlyoutInfo GetFlyoutSlotInfo GetFlyoutTexture GetNumFlyouts",
            },
        ["C_FogOfWar"] =
            {
                "GetFogOfWarForMap GetFogOfWarInfo",
            },
        ["C_FrameManager"] =
            {
                "GetFrameVisibilityState",
            },
        ["C_FriendList"] =
            {
                "AddFriend AddIgnore AddOrDelIgnore AddOrRemoveFriend DelIgnore DelIgnoreByIndex GetFriendInfo",
                "GetFriendInfoByIndex GetIgnoreName GetNumFriends GetNumIgnores GetNumOnlineFriends GetNumWhoResults",
                "GetSelectedFriend GetSelectedIgnore GetWhoInfo GetWhoRaceFilters IsFriend IsIgnored IsIgnoredByGuid",
                "IsLegacyFriendSystemEnabled IsOnIgnoredList RemoveFriend RemoveFriendByIndex SendWho SetFriendNotes",
                "SetFriendNotesByIndex SetSelectedFriend SetSelectedIgnore SetWhoToUi ShowFriends SortWho",
            },
        ["C_GamePad"] =
            {
                "AddSDLMapping ApplyConfigs AxisIndexToConfigName ButtonBindingToIndex ButtonIndexToBinding",
                "ButtonIndexToConfigName ClearLedColor DeleteConfig GetActiveDeviceID GetAllConfigIDs GetAllDeviceIDs",
                "GetAllowHoverEventsWithFreeLook GetCombinedDeviceID GetConfig GetDeviceMappedState GetDeviceRawState",
                "GetLedColor GetPowerLevel IsEnabled SetAllowHoverEventsWithFreeLook SetConfig SetLedColor",
                "SetVibration StickIndexToConfigName StopVibration",
            },
        ["C_GameRules"] =
            {
                "AccountHasSDEnabled AutoConnectToGameModeRealm DoesGameModeHavePromo GetActiveGameMode",
                "GetCurrentEventRealmQueues GetCurrentGameModeDisplayInfo GetCurrentGameModeRecordID",
                "GetDisplayedGameModeRecordIDAtIndex GetForeverExperiencePreset GetGameModeDisplayInfoByRecordID",
                "GetGameModeGlueScreenName GetGameModePromoGlobalString GetGameRuleAsFloat GetGameRuleAsFrameStrata",
                "GetNumDisplayedGameModes IsCharacterlessLoginActive IsClassAllowedForGameMode IsGameModeEnabled",
                "IsGameRuleActive IsHardcoreActive IsMultiActionBarVisibilityForced IsPersonalResourceDisplayEnabled",
                "IsPlunderstorm IsSDHDToggleEnabled IsSelfFoundAllowed IsStandard IsWoWHack",
                "SetForeverExperiencePresetPostLogin SetForeverExperiencePresetPreLogin SetSDHDToggleValue",
            },
        ["C_GamepadTargeting"] =
            {
                "Disable Enable SetFilter",
            },
        ["C_GamepadUI"] =
            {
                "GetFirstGamepadActionBarStorageSlotIndexForActiveStance GetFirstGamepadActionStorageSlotIndex",
                "GetFirstGamepadPetActionStorageSlotIndex IsValidGamepadActionStorageSlotIndex",
                "IsValidGamepadPossessBarStorageSlotIndex",
            },
        ["C_Garrison"] =
            {
                "AddFollowerToMission GetAutoCombatDamageClassValues GetAutoMissionBoardState",
                "GetAutoMissionEnvironmentEffect GetAutoMissionTargetingInfo GetAutoMissionTargetingInfoForSpell",
                "GetAutoTroops GetCombatLogSpellInfo GetCurrentCypherEquipmentLevel",
                "GetCurrentGarrTalentTreeFriendshipFactionID GetCurrentGarrTalentTreeID",
                "GetCyphersToNextEquipmentLevel GetFollowerAutoCombatSpells GetFollowerAutoCombatStats",
                "GetFollowerMissionCompleteInfo GetGarrisonPlotsInstancesForMap GetGarrisonTalentTreeCurrencyTypes",
                "GetGarrisonTalentTreeType GetMaxCypherEquipmentLevel GetMissionCompleteEncounters",
                "GetMissionDeploymentInfo GetMissionEncounterIconInfo GetTalentInfo GetTalentPointsSpentInTalentTree",
                "GetTalentTreeIDsByClassID GetTalentTreeInfo GetTalentTreeResetInfo",
                "GetTalentTreeTalentPointResearchInfo GetTalentUnlockWorldQuest HasAdventures IsAtGarrisonMissionNPC",
                "IsEnvironmentCountered IsFollowerOnCompletedMission IsLandingPageMinimapButtonVisible",
                "IsTalentConditionMet RegenerateCombatLog RemoveFollowerFromMission RushHealAllFollowers",
                "RushHealFollower SetAutoCombatSpellFastForward",
            },
        ["C_GenericWidgetDisplay"] =
            {
                "Acknowledge Close",
            },
        ["C_Glue"] =
            {
                "IsFirstLoadThisSession IsOnGlueScreen",
            },
        ["C_GossipInfo"] =
            {
                "CloseGossip ForceGossip GetActiveQuests GetAvailableQuests GetCompletedOptionDescriptionString",
                "GetCustomGossipDescriptionString GetFriendshipReputation GetFriendshipReputationRanks",
                "GetNumActiveQuests GetNumAvailableQuests GetOptionUIWidgetSetsAndTypesByOptionID GetOptions",
                "GetPoiForUiMapID GetPoiInfo GetText RefreshOptions SelectActiveQuest SelectAvailableQuest",
                "SelectOption SelectOptionByIndex",
            },
        ["C_GuildBank"] =
            {
                "IsGuildBankEnabled",
            },
        ["C_GuildInfo"] =
            {
                "AreGuildEventsEnabled CanEditOfficerNote CanSpeakInGuildChat CanViewOfficerNote Demote Disband",
                "GetGuildNewsInfo GetGuildRankOrder GetGuildTabardInfo GetInfoText GetMOTD GetPreferredPlaySettings",
                "GetPreferredPlaySettingsFeatures GuildControlGetRankFlags GuildRoster Invite IsDiscordStreamSeparate",
                "IsEncounterGuildNewsEnabled IsGuildOfficer IsGuildRankAssignmentAllowed IsGuildReputationEnabled",
                "Leave MemberExistsByName Promote QueryGuildMemberRecipes QueryGuildMembersForRecipe RemoveFromGuild",
                "RequestGuildRename RequestGuildRenameRefund RequestPreferredPlaySettings RequestRenameNameCheck",
                "RequestRenameStatus SetGuildRankOrder SetInfoText SetLeader SetMOTD SetNote SetPreferredPlaySettings",
                "Uninvite",
            },
        ["C_HeirloomInfo"] =
            {
                "AreAllCollectionFiltersChecked AreAllSourceFiltersChecked HeirloomsAvailable IsHeirloomSourceValid",
                "IsUsingDefaultFilters SetAllCollectionFilters SetAllSourceFilters SetDefaultFilters",
            },
        ["C_HouseEditor"] =
            {
                "ActivateHouseEditorMode EnterHouseEditor GetActiveHouseEditorMode GetHouseEditorAvailability",
                "GetHouseEditorModeAvailability GetHouseEditorPlayerType IsHouseEditorActive IsHouseEditorModeActive",
                "IsHouseEditorStatusAvailable LeaveHouseEditor",
            },
        ["C_HouseExterior"] =
            {
                "CancelActiveExteriorEditing GetCoreFixtureOptionsInfo GetCurrentHouseExteriorSize",
                "GetCurrentHouseExteriorType GetHouseExteriorSizeOptions GetHouseExteriorTypeOptions",
                "GetSelectedFixturePointInfo HasHoveredFixture HasSelectedFixturePoint",
                "IsAnyDecorAttachedToCoreFixture IsAnyDecorAttachedToDoor IsAnyDecorAttachedToHouseExterior",
                "IsAnyDecorAttachedToSelectedFixturePoint IsExteriorDecorHidden RemoveFixtureFromSelectedPoint",
                "SelectCoreFixtureOption SelectFixtureOption SetExteriorDecorHidden SetHouseExteriorSize",
                "SetHouseExteriorType",
            },
        ["C_Housing"] =
            {
                "AcceptNeighborhoodOwnership CanEditCharter CanTakeReportScreenshot CreateGuildNeighborhood",
                "CreateNeighborhoodCharter DeclineNeighborhoodOwnership DoesFactionMatchNeighborhood",
                "EditNeighborhoodCharter GetCurrentHouseInfo GetCurrentHouseLevelFavor GetCurrentHouseRefundAmount",
                "GetCurrentNeighborhoodGUID GetHouseLevelFavorForLevel GetHouseLevelRewardsForLevel",
                "GetHousingAccessFlags GetMaxHouseLevel GetNeighborhoodTextureSuffix GetOthersOwnedHouses",
                "GetPlayerOwnedHouses GetTrackedHouseGuid GetUIMapIDForNeighborhood GetVisitCooldownInfo",
                "HasHousingExpansionAccess HouseFinderDeclineNeighborhoodInvitation HouseFinderIgnoreNeighborhood",
                "HouseFinderRequestNeighborhoods HouseFinderRequestReservationAndPort",
                "IsHousingMarketCartFullRemoveEnabled IsHousingMarketEnabled IsHousingMarketShopEnabled",
                "IsHousingServiceEnabled IsInsideHouse IsInsideHouseOrPlot IsInsideOwnedHouse",
                "IsInsideOwnedHouseOrPlot IsInsideOwnedPlot IsInsidePlot IsOnNeighborhoodMap LeaveHouse",
                "OnCharterConfirmationAccepted OnCharterConfirmationClosed OnCreateCharterNeighborhoodClosed",
                "OnCreateGuildNeighborhoodClosed OnHouseFinderClickPlot OnRequestSignatureClicked",
                "OnSignCharterClicked RelinquishHouse RequestCurrentHouseInfo RequestHouseFinderNeighborhoodData",
                "RequestPlayerCharacterList ResetHouse ReturnAfterVisitingHouse SaveHouseSettings",
                "SearchBNetFriendNeighborhoods SearchBNetFriendNeighborhoodsByID SetTrackedHouseGuid StartTutorial",
                "TeleportHome TryRenameNeighborhood ValidateCreateGuildNeighborhoodSize ValidateNeighborhoodName",
                "VisitHouse",
            },
        ["C_HousingBasicMode"] =
            {
                "CancelActiveEditing CommitDecorMovement CommitHouseExteriorPosition FinishPlacingNewDecor",
                "GetHoveredDecorInfo GetSelectedDecorInfo IsDecorSelected IsFreePlaceEnabled IsGridSnapEnabled",
                "IsGridVisible IsHouseExteriorHovered IsHouseExteriorSelected IsHoveringDecor IsPlacingNewDecor",
                "RemoveSelectedDecor RotateDecor RotateHouseExterior SetFreePlaceEnabled SetGridSnapEnabled",
                "SetGridVisible StartPlacingNewDecor StartPlacingPreviewDecor",
            },
        ["C_HousingBlueprint"] =
            {
                "CanExportRoom CanExportTypeFromCurrentLocation CanImportTypeFromCurrentLocation DeleteBlueprint",
                "ExportBlueprint ExportRoomBlueprint GetBlueprintHyperlink GetBlueprintTypeForCode",
                "GetExportAvailability GetFeatureAvailability GetImportAvailability ImportBlueprint IsShareCodeValid",
                "RenameBlueprint RequestBlueprintCollection RequestBlueprintContents",
                "RequestBlueprintContentsForContext StartImportRoomBlueprint UpdateBlueprintStringFromInput",
            },
        ["C_HousingCatalog"] =
            {
                "CreateCatalogSearcher DeletePreviewCartDecor DestroyEntry GetAllFilterTagGroups",
                "GetAllVariantInfosForEntry GetBundleInfo GetCartSizeLimit GetCatalogCategoryAndSubcategoryNames",
                "GetCatalogCategoryInfo GetCatalogEntryInfo GetCatalogEntryInfoByItem GetCatalogEntryInfoByRecordID",
                "GetCatalogEntryRefundTimeStampByRecordID GetCatalogEntryVariantInfo GetCatalogSubcategoryInfo",
                "GetDecorMaxOwnedCount GetDecorTotalOwnedCount GetDestroyableInstanceCount GetFeaturedBundles",
                "GetFeaturedSmallProducts GetMarketInfoForDecor HasFeaturedEntries HousingMarketActionAddToCart",
                "HousingMarketActionClearCart HousingMarketActionRemoveFromCart HousingMarketActionViewBundle",
                "HousingMarketActionViewInStore IsPreviewCartItemShown PromotePreviewDecor",
                "RequestHousingMarketInfoRefresh RequestHousingMarketRefundInfo SearchCatalogCategories",
                "SearchCatalogSubcategories SetPreviewCartItemShown",
            },
        ["C_HousingCleanupMode"] =
            {
                "GetHoveredDecorInfo IsHoveringDecor RemoveSelectedDecor",
            },
        ["C_HousingCustomizeMode"] =
            {
                "ApplyDyeToSelectedDecor ApplyPetToSelectedDecor ApplyThemeToRoom ApplyThemeToSelectedRoomComponent",
                "ApplyWallpaperToAllWalls ApplyWallpaperToSelectedRoomComponent CancelActiveEditing",
                "ClearDyesForSelectedDecor ClearTargetRoomComponent CommitDyesForSelectedDecor GetHoveredDecorInfo",
                "GetHoveredRoomComponentInfo GetNumDyesToRemoveOnSelectedDecor GetNumDyesToSpendOnSelectedDecor",
                "GetPreviewDyesOnSelectedDecor GetRecentlyUsedDyes GetRecentlyUsedThemeSets GetRecentlyUsedWallpapers",
                "GetSelectedDecorInfo GetSelectedDecorPetInfo GetSelectedRoomComponentInfo GetThemeSetInfo",
                "GetWallpapersForRoomComponentType IsDecorSelected IsHouseExteriorDoorHovered IsHoveringDecor",
                "IsHoveringRoomComponent IsRoomComponentSelected RoomComponentSupportsVariant",
                "RoomConnectionSupportsDoorType SetRoomComponentCeilingType SetRoomComponentDoorType",
            },
        ["C_HousingDecor"] =
            {
                "AnyDecorPlacedInRoom CancelActiveEditing CommitDecorMovement EnterPreviewState ExitPreviewState",
                "GetAllMaxPlacementBudgets GetAllPlacedDecor GetAllSpentPlacementBudgets GetDecorAssignedPetName",
                "GetDecorCanAttachPet GetDecorHyperlink GetDecorIcon GetDecorInstanceInfoForGUID GetDecorName",
                "GetHoveredDecorInfo GetMaxPetPlacementBudget GetMaxPlacementBudget GetNumDecorPlaced",
                "GetNumPreviewDecor GetSelectedDecorInfo GetSpentPetPlacementBudget GetSpentPlacementBudget",
                "HasMaxPlacementBudget IsDecorSelected IsGridVisible IsHouseExteriorDoorHovered",
                "IsHouseExteriorHovered IsHoveringDecor IsModeDisabledForPreviewState IsPreviewState",
                "RemovePlacedDecorEntry RemoveSelectedDecor SetGridVisible SetPlacedDecorEntryHovered",
                "SetPlacedDecorEntrySelected",
            },
        ["C_HousingExpertMode"] =
            {
                "CancelActiveEditing CommitDecorMovement CommitHouseExteriorPosition GetHoveredDecorInfo",
                "GetPrecisionSubmode GetPrecisionSubmodeRestriction GetSelectedDecorInfo IsDecorSelected",
                "IsGridVisible IsHouseExteriorHovered IsHouseExteriorSelected IsHoveringDecor RemoveSelectedDecor",
                "ResetPrecisionChanges SelectNextRotationAxis SetGridVisible SetPrecisionIncrementingActive",
                "SetPrecisionSubmode",
            },
        ["C_HousingInspectMode"] =
            {
                "EnterInspectMode ExitInspectMode GetHoveredDecorGUID IsHoveringDecor IsInInspectMode",
            },
        ["C_HousingLayout"] =
            {
                "AnyRoomsOnFloor CanSetViewedFloor CancelActiveLayoutEditing ConfirmStairChoice DeselectFloorplan",
                "DeselectRoomOrDoor GetBaseRoomFloor GetHighestOccupiedFloorIndex GetLowestOccupiedFloorIndex",
                "GetNumActiveRooms GetRoomPlacementBudget GetRoomPlayerIsIn GetSelectedBlueprintFloorplan",
                "GetSelectedDoor GetSelectedFloorplan GetSelectedRoom GetSelectedStairwellRoomCount",
                "GetSpentPlacementBudget GetViewedFloor HasAnySelections HasRoomPlacementBudget",
                "HasSelectedBlueprintFloorplan HasSelectedDoor HasSelectedFloorplan HasSelectedRoom HasStairs",
                "HasValidConnection IsBaseRoom IsDraggingRoom MoveDraggedRoom MoveLayoutCamera RemoveRoom",
                "RoomHasStairs RotateFocusedRoom RotateRoom SelectFloorplan SetViewedFloor StartDrag StopDrag",
                "StopDraggingRoom ZoomLayoutCamera",
            },
        ["C_HousingNeighborhood"] =
            {
                "CanReturnAfterVisitingHouse CancelInviteToNeighborhood DemoteToResident GetCornerstoneHouseInfo",
                "GetCornerstoneNeighborhoodInfo GetCornerstonePurchaseMode GetCurrentNeighborhoodTextureSuffix",
                "GetDiscountedMovePrice GetMoveCooldownTime GetNeighborhoodMapData GetNeighborhoodName",
                "GetNeighborhoodPlotName GetPreviousHouseIdentifier HasPermissionToPurchase",
                "InvitePlayerToNeighborhood IsNeighborhoodManager IsNeighborhoodOwner IsPlayerInOtherPlayersPlot",
                "IsPlotAvailableForPurchase IsPlotOwnedByPlayer OnBulletinBoardClosed OnCornerstoneClosed",
                "PromoteToManager RequestNeighborhoodInfo RequestNeighborhoodRoster RequestPendingNeighborhoodInvites",
                "TransferNeighborhoodOwnership TryEvictPlayer TryMoveHouse TryPurchasePlot",
            },
        ["C_ImmersiveInteraction"] =
            {
                "HasImmersiveInteraction",
            },
        ["C_IncomingSummon"] =
            {
                "HasIncomingSummon IncomingSummonStatus",
            },
        ["C_InputInterfaceStyle"] =
            {
                "GetCurrentStyle",
            },
        ["C_InstanceEncounter"] =
            {
                "IsEncounterInProgress IsEncounterLimitingResurrections IsEncounterSuppressingRelease",
                "ShouldShowTimelineForEncounter",
            },
        ["C_InstanceLeaver"] =
            {
                "IsPlayerLeaver",
            },
        ["C_InterfaceFileManifest"] =
            {
                "GetInterfaceArtFiles",
            },
        ["C_Intl"] =
            {
                "CompareStrings CreateLocaleContext FindBreaks FindStringMatches FoldCase FormatCurrency FormatDate",
                "FormatDateTime FormatNumber FormatTime GetCharacterProperties GetCurrencyFractionDigits",
                "GetCurrencyName GetCurrentLocale GetDisplayName GetSortKey IsNormalized Length Normalize",
                "ParseCurrency ParseNumber SelectPlural ToLower ToTitle ToUpper TransformLocale Transliterate",
            },
        ["C_InvasionInfo"] =
            {
                "AreInvasionsAvailable GetInvasionForUiMapID GetInvasionInfo GetInvasionTimeLeft",
            },
        ["C_IslandsQueue"] =
            {
                "CloseIslandsQueueScreen GetIslandDifficultyInfo GetIslandsMaxGroupSize GetIslandsWeeklyQuestID",
                "QueueForIsland RequestPreloadRewardData",
            },
        ["C_Item"] =
            {
                "ActionBindsItem BindEnchant CanBeRefunded CanItemTransmogAppearance CanScrapItem CanViewItemPowers",
                "ConfirmBindOnUse ConfirmDeleteItem ConfirmNoRefundOnUse ConfirmOnUse DeleteItem DoesItemContainSpec",
                "DoesItemExist DoesItemExistByID DoesItemMatchBonusTreeReplacement DoesItemMatchSpellItemCondition",
                "DoesItemMatchTargetEnchantingSpell DoesItemMatchTrackJump DropItemOnUnit EndBoundTradeable EndRefund",
                "EquipItemByName GetAppliedItemTransmogInfo GetBaseItemTransmogInfo GetCurrentItemLevel",
                "GetCurrentItemTransmogInfo GetDelvePreviewItemLink GetDelvePreviewItemQuality",
                "GetDetailedItemLevelInfo GetFirstTriggeredSpellForItem GetItemChildInfo GetItemClassInfo",
                "GetItemConversionOutputIcon GetItemCooldown GetItemCount GetItemCreationContext GetItemFamily",
                "GetItemGUID GetItemGem GetItemGemID GetItemID GetItemIDByGUID GetItemIDForItemInfo GetItemIcon",
                "GetItemIconByID GetItemInfo GetItemInfoInstant GetItemInventorySlotInfo GetItemInventorySlotKey",
                "GetItemInventoryType GetItemInventoryTypeByID GetItemLearnTransmogSet GetItemLink GetItemLinkByGUID",
                "GetItemLocation GetItemMaxStackSize GetItemMaxStackSizeByID GetItemName GetItemNameByID",
                "GetItemNumAddedSockets GetItemNumSockets GetItemQuality GetItemQualityByID GetItemQualityColor",
                "GetItemSetInfo GetItemSpecInfo GetItemSpell GetItemStatDelta GetItemStats GetItemSubClassInfo",
                "GetItemUniqueness GetItemUniquenessByID GetItemUpgradeInfo GetLimitedCurrencyItemInfo",
                "GetSetBonusesForSpecializationByItemID GetStackCount GetWeaponEnchantInfo IsAnimaItemByID",
                "IsArtifactPowerItem IsBound IsBoundToAccountUntilEquip IsConsumableItem IsCorruptedItem",
                "IsCosmeticItem IsCurioItem IsCurrentItem IsDecorItem IsDressableItemByID IsEquippableItem",
                "IsEquippedItem IsEquippedItemType IsHarmfulItem IsHelpfulItem IsItemBindToAccount",
                "IsItemBindToAccountUntilEquip IsItemConduit IsItemConvertibleAndValidForPlayer IsItemCorrupted",
                "IsItemCorruptionRelated IsItemCorruptionResistant IsItemDataCached IsItemDataCachedByID",
                "IsItemGUIDInInventory IsItemInRange IsItemKeystoneByID IsItemSpecificToPlayerClass IsLocked",
                "IsRelicItem IsUsableItem ItemHasRange LockItem LockItemByGUID PickupItem ReplaceEnchant",
                "ReplaceTradeEnchant ReplaceTradeskillEnchant RequestLoadItemData RequestLoadItemDataByID UnlockItem",
                "UnlockItemByGUID UseItemByName",
            },
        ["C_ItemInteraction"] =
            {
                "ClearPendingItem CloseUI GetChargeInfo GetItemConversionCurrencyCost GetItemInteractionInfo",
                "GetItemInteractionSpellId InitializeFrame PerformItemInteraction Reset SetPendingItem",
            },
        ["C_ItemSocketInfo"] =
            {
                "AcceptSockets ClickSocketButton CloseSocketInfo CompleteSocketing GetCurrUIType",
                "GetExistingSocketInfo GetExistingSocketLink GetNewSocketInfo GetNewSocketLink GetNumSockets",
                "GetSocketItemBoundTradeable GetSocketItemInfo GetSocketItemRefundable GetSocketTypes",
                "HasBoundGemProposed IsArtifactRelicItem",
            },
        ["C_ItemUpgrade"] =
            {
                "CanUpgradeItem ClearItemUpgrade CloseItemUpgrade GetHighWatermarkForItem GetHighWatermarkForSlot",
                "GetHighWatermarkSlotForItem GetItemHyperlink GetItemUpgradeCurrentLevel GetItemUpgradeEffect",
                "GetItemUpgradeItemInfo GetItemUpgradePvpItemLevelDeltaValues GetNumItemUpgradeEffects IsItemBound",
                "SetItemUpgradeFromCursorItem SetItemUpgradeFromLocation UpgradeItem",
            },
        ["C_KeyBindings"] =
            {
                "ActivateBindingContext DeactivateBindingContext GetBindingByKey GetBindingContextForAction",
                "GetBindingIndex GetCustomBindingType GetSearchTagsForAction GetTurnStrafeStyle",
                "IsBindingContextActive SetTurnStrafeStyle UpdateTurnStrafeBindingsForCharacter",
            },
        ["C_LFGInfo"] =
            {
                "AreCrossFactionGroupQueuesAllowed CanPlayerUseGroupFinder CanPlayerUseLFD CanPlayerUseLFR",
                "CanPlayerUsePVP CanPlayerUsePremadeGroup CanPlayerUseScenarioFinder ConfirmLfgExpandSearch",
                "DoesActivePartyMeetPremadeLaunchCount DoesCrossFactionQueueRequireFullPremade",
                "GetActiveLFGDungeonName GetAllEntriesForCategory GetDungeonInfo GetLFDLockStates GetLevelUpInstances",
                "GetRoleCheckDifficultyDetails HideNameFromUI IsGroupFinderEnabled IsInLFGFollowerDungeon",
                "IsInMatchmadeRaidWithoutRoleRequirements IsLFDEnabled IsLFGFollowerDungeon IsLFREnabled",
            },
        ["C_LFGList"] =
            {
                "CanActiveEntryUseAutoAccept CanCreateQuestGroup CanCreateScenarioGroup ClearApplicationTextFields",
                "ClearCreationTextFields ClearSearchTextFields ConfirmCensoredActiveEntry",
                "CopyActiveEntryInfoToCreationFields CreateListing CreateScenarioListing DoesCensoredTextMatch",
                "DoesEntryTitleMatchPrebuiltTitle GetActiveEntryInfo GetActivityFullName GetActivityGroupInfo",
                "GetActivityInfoTable GetAdvancedFilter GetApplicantBestDungeonScore",
                "GetApplicantDungeonScoreForListing GetApplicantInfo GetApplicantPvpRatingInfoForListing",
                "GetAvailableActivityGroups GetFilteredSearchResults GetGroupLeaverCountsByRole",
                "GetKeystoneForActivity GetLfgCategoryInfo GetOwnedKeystoneActivityAndGroupAndLevel",
                "GetPlaystyleString GetPremadeGroupFinderStyle GetSearchResultInfo GetSearchResultLeaderInfo",
                "GetSearchResultPlayerInfo GetSearchResults HasActiveEntryInfo HasSearchResultInfo",
                "IsCensoredActiveEntryUnresolved IsPlayerAuthenticatedForLFG IsPlayerValidForEndgameFieldEdits",
                "IsPremadeGroupFinderEnabled ListingUsesEndgameEditRestrictions ReportGroupAsAdvertisement",
                "RevealCensoredActiveEntry RevealCensoredSearchResult SaveAdvancedFilter Search SetEntryTitle",
                "SetSearchToActivity SetSearchToQuestID SetSearchToScenarioID UpdateListing",
                "ValidateRequiredDungeonScore ValidateRequiredPvpRatingForActivity",
            },
        ["C_LFGListRoles"] =
            {
                "GetRoles GetSavedRoles SetRoles",
            },
        ["C_LegendaryCrafting"] =
            {
                "CloseRuneforgeInteraction CraftRuneforgeLegendary GetRuneforgeItemPreviewInfo",
                "GetRuneforgeLegendaryComponentInfo GetRuneforgeLegendaryCost GetRuneforgeLegendaryCraftSpellID",
                "GetRuneforgeLegendaryCurrencies GetRuneforgeLegendaryUpgradeCost GetRuneforgeModifierInfo",
                "GetRuneforgeModifiers GetRuneforgePowerInfo GetRuneforgePowerSlots GetRuneforgePowers",
                "GetRuneforgePowersByClassSpecAndCovenant IsRuneforgeLegendary IsRuneforgeLegendaryMaxLevel",
                "IsUpgradeItemValidForRuneforgeLegendary IsValidRuneforgeBaseItem MakeRuneforgeCraftDescription",
                "UpgradeRuneforgeLegendary",
            },
        ["C_LevelLink"] =
            {
                "IsActionLocked IsSpellLocked",
            },
        ["C_LevelSquish"] =
            {
                "ConvertFollowerLevel ConvertPlayerLevel",
            },
        ["C_LimitedInput"] =
            {
                "LimitedInputAllowed",
            },
        ["C_LiveEvent"] =
            {
                "OnLiveEventBannerClicked OnLiveEventPopupClicked",
            },
        ["C_LobbyMatchmakerInfo"] =
            {
                "AbandonQueue EnterQueue GetCurrQueuePlaylistEntry GetCurrQueueState GetQueueFromMainlineEnabled",
                "GetQueueStartTime IsInQueue RespondToQueuePop",
            },
        ["C_Log"] =
            {
                "LogErrorMessage LogMessage LogMessageWithPriority LogWarningMessage",
            },
        ["C_Loot"] =
            {
                "GetLootRollDuration IsLegacyLootModeEnabled",
            },
        ["C_LootFrame"] =
            {
                "TryAutoLoot",
            },
        ["C_LootHistory"] =
            {
                "GetAllEncounterInfos GetInfoForEncounter GetLootHistoryTime GetSortedDropsForEncounter",
                "GetSortedInfoForDrop",
            },
        ["C_LootJournal"] =
            {
                "GetItemSetItems GetItemSets",
            },
        ["C_LoreText"] =
            {
                "RequestLoreTextForCampaignID",
            },
        ["C_LossOfControl"] =
            {
                "GetActiveLossOfControlData GetActiveLossOfControlDataByUnit GetActiveLossOfControlDataCount",
                "GetActiveLossOfControlDataCountByUnit GetActiveLossOfControlDuration",
            },
        ["C_MacOptions"] =
            {
                "AreOSShortcutsDisabled GetGameBundleName HasNewStyleInputMonitoring IsInputMonitoringEnabled",
                "IsMicrophoneEnabled IsUniversalAccessEnabled OpenInputMonitoring OpenMicrophoneRequestDialogue",
                "OpenUniversalAccess SetOSShortcutsDisabled",
            },
        ["C_Macro"] =
            {
                "GetMacroName GetSelectedMacroIcon RunMacroText SetMacroExecuteLineCallback",
            },
        ["C_Mail"] =
            {
                "CanCheckInbox GetCraftingOrderMailInfo HasInboxMoney IsCODEnabled IsCommandPending SetOpeningAll",
            },
        ["C_MajorFactions"] =
            {
                "GetCurrentRenownLevel GetMajorFactionData GetMajorFactionIDs GetMajorFactionProgressionInfo",
                "GetMajorFactionRenownInfo GetRenownLevels GetRenownNPCFactionID GetRenownRewardsForLevel",
                "GetTotalReputationForRenownLevel HasMaximumRenown IsMajorFactionHiddenFromExpansionPage",
                "IsWeeklyRenownCapped ShouldDisplayMajorFactionAsJourney ShouldUseJourneyRewardTrack",
            },
        ["C_Map"] =
            {
                "CanSetUserWaypointOnMap ClearUserWaypoint CloseWorldMapInteraction GetAreaInfo GetBestMapForUnit",
                "GetBountySetMaps GetFallbackWorldMapID GetMapArtBackgroundAtlas GetMapArtHelpTextPosition",
                "GetMapArtID GetMapArtLayerTextures GetMapArtLayers GetMapArtZoneTextPosition GetMapBannersForMap",
                "GetMapChildrenInfo GetMapDisplayInfo GetMapGroupID GetMapGroupMembersInfo",
                "GetMapHighlightInfoAtPosition GetMapHighlightPulseInfo GetMapInfo GetMapInfoAtPosition GetMapLevels",
                "GetMapLinksForMap GetMapPosFromWorldPos GetMapRectOnMap GetMapWorldSize GetPlayerMapPosition",
                "GetUserWaypoint GetUserWaypointFromHyperlink GetUserWaypointHyperlink GetUserWaypointPositionForMap",
                "GetWorldPosFromMapPos HasUserWaypoint IsCityMap IsMapValidForNavBarDropdown MapHasArt OpenWorldMap",
                "RequestPreloadMap SetUserWaypoint",
            },
        ["C_MapExplorationInfo"] =
            {
                "GetExploredAreaIDsAtPosition GetExploredMapTextures",
            },
        ["C_MerchantFrame"] =
            {
                "GetBuybackItemID GetItemInfo GetMerchantCurrencies GetNumJunkItems IsMerchantItemRefundable",
                "IsSellAllJunkEnabled SellAllJunkItems",
            },
        ["C_Minimap"] =
            {
                "CanTrackBattlePets ClearAllTracking ClearMinimapInsetInfo GetDefaultTrackingValue",
                "GetDrawGroundTextures GetNumQuestPOIWorldEffects GetNumTrackingTypes GetPOITextureCoords",
                "GetTrackingFilter GetTrackingInfo GetUiMapID GetViewRadius IsFilteredOut IsInsideQuestBlob",
                "IsRotateMinimapIgnored IsTrackingAccountCompletedQuests IsTrackingBattlePets IsTrackingHiddenQuests",
                "SetDrawGroundTextures SetIgnoreRotateMinimap SetMinimapInsetInfo SetTracking ShouldUseHybridMinimap",
            },
        ["C_ModelInfo"] =
            {
                "AddActiveModelScene AddActiveModelSceneActor ClearActiveModelScene ClearActiveModelSceneActor",
                "GetModelSceneActorDisplayInfoByID GetModelSceneActorInfoByID GetModelSceneCameraInfoByID",
                "GetModelSceneInfoByID",
            },
        ["C_ModifiedInstance"] =
            {
                "GetModifiedInstanceInfoFromMapID",
            },
        ["C_MountJournal"] =
            {
                "ApplyMountEquipment AreMountEquipmentEffectsSuppressed ClearFanfare ClearRecentFanfares Dismiss",
                "GetAllCreatureDisplayIDsForMountID GetAppliedMountEquipmentID GetCollectedDragonridingMounts",
                "GetCollectedFilterSetting GetDisplayedMountAllCreatureDisplayInfo GetDisplayedMountID",
                "GetDisplayedMountInfo GetDisplayedMountInfoExtra GetDynamicFlightModeSpellID GetIsFavorite",
                "GetMountAllCreatureDisplayInfoByID GetMountEquipmentUnlockLevel GetMountFromItem GetMountFromSpell",
                "GetMountIDs GetMountInfoByID GetMountInfoExtraByID GetMountLink GetMountUsabilityByID",
                "GetNumDisplayedMounts GetNumMounts GetNumMountsNeedingFanfare HasDisplayableMount",
                "IsDragonridingUnlocked IsItemMountEquipment IsMountEquipmentApplied IsSourceChecked IsTypeChecked",
                "IsUsingDefaultFilters IsValidSourceFilter IsValidTypeFilter MountEquipmentAvailable NeedsFanfare",
                "Pickup PickupDynamicFlightMode SetAllSourceFilters SetAllTypeFilters SetCollectedFilterSetting",
                "SetDefaultFilters SetIsFavorite SetSearch SetSourceFilter SetTypeFilter SummonByID",
                "SwapDynamicFlightMode",
            },
        ["C_MythicPlus"] =
            {
                "GetCurrentAffixes GetCurrentSeason GetCurrentSeasonValues GetCurrentUIDisplaySeason",
                "GetEndOfRunGearSequenceLevel GetLastWeeklyBestInformation GetOwnedKeystoneChallengeMapID",
                "GetOwnedKeystoneLevel GetOwnedKeystoneMapID GetRewardLevelForDifficultyLevel",
                "GetRewardLevelFromKeystoneLevel GetRunHistory GetSeasonBestAffixScoreInfoForMap GetSeasonBestForMap",
                "GetSeasonBestMythicRatingFromThisExpansion GetWeeklyBestForMap GetWeeklyChestRewardLevel",
                "IsMythicPlusActive RequestCurrentAffixes RequestMapInfo RequestRewards",
            },
        ["C_NamePlate"] =
            {
                "GetNamePlateForUnit GetNamePlateSize GetNamePlates SetNamePlateSize",
            },
        ["C_NamePlateManager"] =
            {
                "GetNamePlateHitTestInsets IsNamePlateUnitBehindCamera SetNamePlateHitTestInsets",
                "SetNamePlateSimplified",
            },
        ["C_NameUtil"] =
            {
                "ReplaceSurnameSeparatorWithLinkSeparator",
            },
        ["C_Navigation"] =
            {
                "GetDistance GetFrame GetNearestPartyMemberToken GetNextWaypointForMap GetTargetState",
                "HasValidScreenPosition WasClampedToScreen",
            },
        ["C_NeighborhoodInitiative"] =
            {
                "AddTrackedInitiativeTask GetActiveNeighborhood GetAvailableHouseXP GetInitiativeActivityLogInfo",
                "GetInitiativeTaskChatLink GetInitiativeTaskInfo GetInitiativeTaskRewardScaling",
                "GetNeighborhoodInitiativeInfo GetRequiredLevel GetTrackedInitiativeTasks IsInitiativeEnabled",
                "IsPlayerInNeighborhoodGroup IsViewingActiveNeighborhood PlayerHasInitiativeAccess",
                "PlayerMeetsRequiredLevel RemoveTrackedInitiativeTask RequestInitiativeActivityLog",
                "RequestNeighborhoodInitiativeInfo SetActiveNeighborhood SetViewingNeighborhood",
            },
        ["C_NewItems"] =
            {
                "ClearAll IsNewItem RemoveNewItem",
            },
        ["C_PaperDollInfo"] =
            {
                "AmmoNeeded CanAutoEquipCursorItem CancelTemporaryEnchantment CursorCanGoInSlot GetArmorEffectiveness",
                "GetArmorEffectivenessAgainstTarget GetInspectAzeriteItemEmpoweredChoices GetInspectGuildInfo",
                "GetInspectItemLevel GetInspectRatedBGBlitzData GetInspectRatedBGData GetInspectRatedSoloShuffleData",
                "GetInventorySlotInfo GetInventorySlotInfoForInvSlot GetMinItemLevel GetStaggerPercentage",
                "GetTemporaryEnchantmentInfo IsInventorySlotEnabled IsRangedSlotShown OffhandHasShield",
                "OffhandHasWeapon",
            },
        ["C_PartyInfo"] =
            {
                "AllowedToDoPartyConversion CanFormCrossFactionParties CanInvite CanStartInstanceAbandonVote",
                "ChallengeModeRestrictionsActive ConfirmConvertToRaid ConfirmInviteTravelPass ConfirmInviteUnit",
                "ConfirmLeaveParty ConfirmReadyCheck ConfirmRequestInviteFromUnit ConvertToParty ConvertToRaid",
                "DelveTeleportOut DemoteAssistant DoCountdown DoReadyCheck GetActiveCategories",
                "GetAvailableLootMethods GetInstanceAbandonShutdownTime GetInstanceAbandonVoteCooldownTime",
                "GetInstanceAbandonVoteRequirements GetInstanceAbandonVoteResponse GetInstanceAbandonVoteTime",
                "GetInviteConfirmationInvalidQueues GetInviteReferralInfo GetLootMethod GetLootMethodStyle",
                "GetMinItemLevel GetMinLevel GetNumInstanceAbandonGroupVoteResponses GetRestrictPings InviteUnit",
                "IsChallengeModeActive IsChallengeModeKeystoneOwner IsCrossFactionParty IsDelveComplete",
                "IsDelveInProgress IsGUIDInGroup IsLootMethodAvailable IsPartyFull IsPartyInJailersTower",
                "IsPartyWalkIn IsRaidListEnabled IsRaidListSupported LeaveParty PromoteToAssistant PromoteToLeader",
                "RequestInviteFromUnit SetEveryoneIsAssistant SetInstanceAbandonVoteResponse SetLootMethod",
                "SetRestrictPings StartInstanceAbandonVote UninviteUnit",
            },
        ["C_PartyPose"] =
            {
                "ExtraAction GetPartyPoseInfoByID GetPartyPoseInfoByMapID HasExtraAction",
            },
        ["C_PerksActivities"] =
            {
                "AddTrackedPerksActivity ClearPerksActivitiesPendingCompletion GetAllPerksActivityTags",
                "GetPerksActivitiesInfo GetPerksActivitiesPendingCompletion GetPerksActivityChatLink",
                "GetPerksActivityInfo GetPerksUIThemePrefix GetTrackedPerksActivities RemoveTrackedPerksActivity",
            },
        ["C_PerksProgram"] =
            {
                "ClearFrozenPerksVendorItem CloseInteraction GetAvailableCategoryIDs GetAvailableVendorItemIDs",
                "GetCategoryInfo GetCurrencyAmount GetDraggedPerksVendorItem GetFrozenPerksVendorItemInfo",
                "GetPendingChestRewards GetPerksProgramItemDisplayInfo GetTimeRemaining GetVendorItemInfo",
                "GetVendorItemInfoRefundTimeLeft IsAttackAnimToggleEnabled IsFrozenPerksVendorItem",
                "IsMountSpecialAnimToggleEnabled ItemSelectedTelemetry PickupPerksVendorItem RequestCartCheckout",
                "RequestPendingChestRewards RequestPurchase RequestRefund ResetHeldItemDragAndDrop",
                "SetFrozenPerksVendorItem",
            },
        ["C_PetBattles"] =
            {
                "GetBreedQuality GetIcon GetName IsPlayerNPC IsWildBattle",
            },
        ["C_PetInfo"] =
            {
                "CanPetEatItem GetPetFoodTypes GetPetHappiness GetPetLoyalty GetPetTalentTree GetPetTamersForMap",
                "GetPetTrainingPoints GetPetUIModelSceneID GetSpellForPetAction IsPetActionPassive",
                "IsPetOrderMoveToPending PetAbandon PetAssistMode PetRename",
            },
        ["C_PetJournal"] =
            {
                "ClearHoveredBattlePet ClearSearchFilter DismissSummonedPet GetDisplayIDByIndex",
                "GetDisplayProbabilityByIndex GetNonBattlePetLinkByIndex GetNumDisplays GetNumPetsInJournal",
                "GetOwnedPetIDs GetPetAbilityInfo GetPetAbilityListTable GetPetInfoTableByPetID",
                "GetPetInfoTableBySpeciesID GetPetLoadOutInfo GetPetSummonInfo GetSearchFilter HasFavoritePets",
                "IsCurrentlySummoned IsUsingDefaultFilters PetIsSummonable PetUsesRandomDisplay SetDefaultFilters",
                "SetHoveredBattlePet SetSearchFilter SpellTargetBattlePet",
            },
        ["C_PhotoSharing"] =
            {
                "BeginAuthorizationFlow ClearAuthorization CompleteAuthorizationFlow GetCropRatio",
                "GetPhotoSharingAuthURL GetStatus IsAuthorized IsEnabled SetScreenshotPreviewTexture TakePhoto",
                "UploadPhotoToService",
            },
        ["C_Ping"] =
            {
                "GetCooldownInfo GetDefaultPingOptions GetTextureKitForType IsPingSystemEnabled SendMacroPing",
                "TogglePingListener",
            },
        ["C_PingSecure"] =
            {
                "ClearHitTestPingInfo CreateFrame DisplayError GetTargetPingReceiver SendHitTestPing",
                "SendPlayerItemPing SendPlayerSpellCategoryPing SendPlayerSpellPing SendUnitPing SetHitTestPingTarget",
                "SetHitTestTargetAndSendPing SetPendingPingOffScreenCallback SetPingCooldownStartedCallback",
                "SetPingPinFrameAddedCallback SetPingPinFrameRemovedCallback",
                "SetPingPinFrameScreenClampStateUpdatedCallback SetPingRadialWheelCreatedCallback",
                "SetSendMacroPingCallback SetTogglePingListenerCallback",
            },
        ["C_PlayerChoice"] =
            {
                "GetCurrentPlayerChoiceInfo GetNumRerolls GetRemainingTime IsWaitingForPlayerChoiceResponse",
                "OnUIClosed RequestRerollPlayerChoice SendPlayerChoiceResponse",
            },
        ["C_PlayerInfo"] =
            {
                "CanPlayerEnterChromieTime CanPlayerUseAreaLoot CanPlayerUseMountEquipment CanUseItem GUIDIsPlayer",
                "GetAlternateFormInfo GetClass GetContentDifficultyCreatureForPlayer",
                "GetContentDifficultyQuestForPlayer GetDisplayID GetGlidingInfo GetInstancesUnlockedAtLevel GetName",
                "GetNativeDisplayID GetPetStableCreatureDisplayInfoID GetPlayerCharacterData",
                "GetPlayerMythicPlusRatingSummary GetRace GetSex HasAccountInventoryLock HasVisibleInvSlot",
                "IsAccountBankEnabled IsCharacterBankEnabled IsConnected IsDisplayRaceNative",
                "IsExpansionLandingPageUnlockedForPlayer IsMirrorImage IsPlayerEligibleForNPE",
                "IsPlayerEligibleForNPEv2 IsPlayerInChromieTime IsPlayerInRPE IsPlayerInTimerunningHeroicWorldTier",
                "IsPlayerNPERestricted IsReturningCharacter IsSelfFoundActive IsTradingPostAvailable",
                "IsTravelersLogAvailable IsTutorialsTabAvailable ShouldDisplaySurname UnitIsSameServer",
            },
        ["C_PlayerInteractionManager"] =
            {
                "ClearInteraction ConfirmationInteraction InteractUnit IsInteractingWithNpcOfType IsReplacingUnit",
                "IsValidNPCInteraction ReopenInteraction ShardTransferConfirm",
            },
        ["C_PlayerMentorship"] =
            {
                "GetMentorLevelRequirement GetMentorRequirements GetMentorshipStatus IsActivePlayerConsideredNewcomer",
                "IsMentorRestricted",
            },
        ["C_ProfSpecs"] =
            {
                "CanRefundPath CanUnlockTab GetChildrenForPath GetConfigIDForSkillLine GetCurrencyInfoForSkillLine",
                "GetDefaultSpecSkillLine GetDescriptionForPath GetDescriptionForPerk GetEntryIDForPerk",
                "GetNewSpecReminderProfName GetPerksForPath GetRootPathForTab GetSourceTextForPath",
                "GetSpecTabIDsForSkillLine GetSpecTabInfo GetSpendCurrencyForPath GetSpendEntryForPath",
                "GetStateForPath GetStateForPerk GetStateForTab GetTabInfo GetUnlockEntryForPath GetUnlockRankForPerk",
                "ShouldShowPointsReminder ShouldShowPointsReminderForSkillLine ShouldShowSpecTab",
                "SkillLineHasSpecialization",
            },
        ["C_PvP"] =
            {
                "ArePvpTalentsUnlocked AreTrainingGroundsEnabled CanDisplayDeaths CanDisplayHonorableKills",
                "CanPlayerUseRatedPVPUI CanPlayerUseTrainingGroundsUI CanSurrenderArena CanToggleWarMode",
                "CanToggleWarModeInArea DoesMatchOutcomeAffectRating GetActiveBrawlInfo GetActiveMatchBracket",
                "GetActiveMatchDuration GetActiveMatchState GetActiveMatchWinner GetArenaCrowdControlDuration",
                "GetArenaCrowdControlInfo GetArenaRewards GetArenaSkirmishRewards GetAssignedSpecForBattlefieldQueue",
                "GetAvailableBrawlInfo GetBattlefieldFlagPosition GetBattlefieldVehicleInfo GetBattlefieldVehicles",
                "GetBattlegroundInfo GetBrawlRewards GetBrawlSoloRBGMinItemLevel GetCustomVictoryStatID",
                "GetGlobalPvpScalingInfoForSpecID GetHonorRewardInfo GetLevelUpBattlegrounds GetMatchPVPStatColumn",
                "GetMatchPVPStatColumns GetNextHonorLevelForReward GetOutdoorPvPWaitTime",
                "GetPVPActiveMatchPersonalRatedInfo GetPVPActiveRatedMatchDeserterPenalty",
                "GetPVPSeasonRewardAchievementID GetPersonalRatedBGBlitzSpecStats",
                "GetPersonalRatedSoloShuffleSpecStats GetPostMatchCurrencyRewards GetPostMatchItemRewards",
                "GetPvpTalentsUnlockedLevel GetPvpTierID GetPvpTierInfo GetRandomBGInfo GetRandomBGRewards",
                "GetRandomEpicBGInfo GetRandomEpicBGRewards GetRandomTrainingGroundArenaRewards",
                "GetRandomTrainingGroundBGRewards GetRatedBGRewards GetRatedSoloRBGMinItemLevel",
                "GetRatedSoloRBGRewards GetRatedSoloShuffleMinItemLevel GetRatedSoloShuffleRewards",
                "GetRewardItemLevelsByTierEnum GetScoreInfo GetScoreInfoByPlayerGuid GetSeasonBestInfo",
                "GetSkirmishInfo GetSpecialEventBrawlInfo GetTeamInfo GetTrainingGrounds GetUIDisplaySeason",
                "GetWarModeRewardBonus GetWarModeRewardBonusDefault GetWeeklyChestInfo GetZonePVPInfo",
                "HasArenaSkirmishWinToday HasMatchStarted HasRandomTrainingGroundArenaWinToday",
                "HasRandomTrainingGroundBGWinToday IsActiveBattlefield IsActiveMatchRegistered IsArena IsBattleground",
                "IsBattlegroundEnlistmentBonusActive IsBrawlSoloRBG IsBrawlSoloShuffle IsInBrawl",
                "IsInRatedMatchWithDeserterPenalty IsMatchActive IsMatchComplete IsMatchConsideredArena",
                "IsMatchFactional IsPVPMap IsRatedArena IsRatedBattleground IsRatedMap IsRatedSoloRBG",
                "IsRatedSoloShuffle IsSoloRBG IsSoloShuffle IsSubZonePVPPOI IsTrainingGroundsArena",
                "IsTrainingGroundsBG IsWarModeActive IsWarModeDesired IsWarModeFeatureEnabled JoinBattlefield",
                "JoinBrawl JoinRandomTrainingGroundArena JoinRandomTrainingGroundBG JoinRatedBGBlitz",
                "JoinTrainingGround RequestCrowdControlSpell SetPVP SetWarModeDesired StartSoloRBGWarGameByName",
                "StartSpectatorSoloRBGWarGame TogglePVP ToggleWarMode",
            },
        ["C_QuestHub"] =
            {
                "IsAreaPOICurrentlyRelatedToHub IsQuestCurrentlyRelatedToHub",
            },
        ["C_QuestInfoSystem"] =
            {
                "GetQuestClassification GetQuestHasShortExpirationWarning GetQuestLogRewardFavor",
                "GetQuestRewardCurrencies GetQuestRewardSpellInfo GetQuestRewardSpells GetQuestShouldToastCompletion",
                "HasQuestRewardCurrencies HasQuestRewardSpells",
            },
        ["C_QuestItemUse"] =
            {
                "CanUseQuestItemOnObject",
            },
        ["C_QuestLine"] =
            {
                "GetAvailableQuestLines GetForceVisibleQuests GetQuestLineInfo GetQuestLineQuests IsComplete",
                "QuestLineIgnoresAccountCompletedFiltering RequestQuestLinesForMap",
            },
        ["C_QuestLog"] =
            {
                "AbandonQuest AddQuestWatch AddWorldQuestWatch CanAbandonQuest DoesQuestAwardReputationWithFaction",
                "GetAbandonQuest GetAbandonQuestItems GetActivePreyQuest GetActiveThreatMaps GetAllCompletedQuestIDs",
                "GetBountiesForMapID GetBountySetInfoForMapID GetDistanceSqToQuest GetHeaderIndexForQuest GetInfo",
                "GetLogIndexForQuestID GetMapForQuestPOIs GetMaxNumQuests GetMaxNumQuestsCanAccept GetNextWaypoint",
                "GetNextWaypointForMap GetNextWaypointText GetNumQuestLogEntries GetNumQuestObjectives",
                "GetNumQuestWatches GetNumWorldQuestWatches GetQuestAdditionalHighlights GetQuestDetailsTheme",
                "GetQuestDifficultyLevel GetQuestIDForLogIndex GetQuestIDForQuestWatchIndex",
                "GetQuestIDForWorldQuestWatchIndex GetQuestLogMajorFactionReputationRewards GetQuestLogPortraitGiver",
                "GetQuestObjectives GetQuestRewardCurrencies GetQuestRewardCurrencyInfo GetQuestTagInfo",
                "GetQuestTimers GetQuestType GetQuestWatchType GetQuestsOnMap GetRequiredMoney GetSelectedQuest",
                "GetSuggestedGroupSize GetTimeAllowed GetTitleForLogIndex GetTitleForQuestID GetTrivialRange",
                "GetZoneStoryInfo HasActiveThreats IsAccountQuest IsComplete IsEliteQuest IsFailed IsImportantQuest",
                "IsMetaQuest IsOnMap IsOnQuest IsPushableQuest IsQuestBounty IsQuestCalling IsQuestCriteriaForBounty",
                "IsQuestDisabledForSession IsQuestFlaggedCompleted IsQuestFlaggedCompletedOnAccount",
                "IsQuestFromContentPush IsQuestInvasion IsQuestReplayable IsQuestReplayedRecently IsQuestTask",
                "IsQuestTrivial IsRepeatableQuest IsThreatQuest IsUnitOnQuest IsWorldQuest QuestCanHaveWarModeBonus",
                "QuestContainsFirstTimeRepBonusForPlayer QuestHasQuestSessionBonus QuestHasWarModeBonus",
                "QuestIgnoresAccountCompletedFiltering ReadyForTurnIn RemoveQuestWatch RemoveWorldQuestWatch",
                "RequestLoadQuestByID SetAbandonQuest SetMapForQuestPOIs SetSelectedQuest ShouldDisplayTimeRemaining",
                "ShouldShowQuestRewards SortQuestWatches UnitIsRelatedToActiveQuest UpdateCampaignHeaders",
            },
        ["C_QuestOffer"] =
            {
                "GetHideRequiredItems GetQuestOfferMajorFactionReputationRewards GetQuestRequiredCurrencyInfo",
                "GetQuestRewardCurrencyInfo",
            },
        ["C_QuestSession"] =
            {
                "CanStart CanStop Exists GetAvailableSessionCommand GetPendingCommand GetProposedMaxLevelForSession",
                "GetSessionBeginDetails GetSuperTrackedQuest HasJoined HasPendingCommand RequestSessionStart",
                "RequestSessionStop SendSessionBeginResponse SetQuestIsSuperTracked",
            },
        ["C_RaidLocks"] =
            {
                "GetRedirectedDifficultyID IsEncounterComplete IsRaidLockExtendFeatureEnabled",
                "IsRaidLockExtendFeatureSupported",
            },
        ["C_RecentAllies"] =
            {
                "CanSetRecentAllyNote GetRecentAllies GetRecentAllyByFullName GetRecentAllyByGUID",
                "IsInteractionCategoryFilterSupportedForCurrentGameType IsRecentAllyByFullName IsRecentAllyByGUID",
                "IsRecentAllyDataReady IsRecentAllyPinned IsSystemEnabled IsSystemSupported SearchRecentAllies",
                "SetRecentAllyNote SetRecentAllyPinned TryRequestRecentAlliesData",
            },
        ["C_RecruitAFriend"] =
            {
                "CanSummonFriend ClaimActivityReward ClaimNextReward GenerateRecruitmentLink GetRAFInfo",
                "GetRAFSystemInfo GetRecruitActivityRequirementsText GetRecruitInfo GetSummonFriendCooldown",
                "IsRecruitAFriendLinked IsRecruitingEnabled IsSystemEnabled IsSystemSupported RemoveRAFRecruit",
                "RequestUpdatedRecruitmentInfo SummonFriend",
            },
        ["C_RemixArtifactUI"] =
            {
                "ClearRemixArtifactItem GetAppearanceInfoByID GetArtifactArtInfo GetArtifactItemInfo",
                "GetCurrArtifactItemID GetCurrItemSpecIndex GetCurrTraitTreeID ItemInSlotIsRemixArtifact",
            },
        ["C_ReportSystem"] =
            {
                "CanReportPlayer CanReportPlayerForLanguage GetMajorCategoriesForReportType GetMajorCategoryString",
                "GetMinorCategoriesForReportTypeAndMajorCategory GetMinorCategoryString ReportServerLag",
                "ReportStuckInCombat RequiresScreenshotForReportType SendReport SetScreenshotPreviewTexture",
                "TakeReportScreenshot",
            },
        ["C_Reputation"] =
            {
                "AreLegacyReputationsShown CollapseAllFactionHeaders CollapseFactionHeader ExpandAllFactionHeaders",
                "ExpandFactionHeader GetFactionDataByID GetFactionDataByIndex GetFactionParagonInfo",
                "GetGuildFactionData GetGuildRepExpirationTime GetNumFactions GetReputationSortType",
                "GetSelectedFaction GetWatchedFactionData IsAccountWideReputation IsFactionActive IsFactionParagon",
                "IsFactionParagonForCurrentPlayer IsMajorFaction RequestFactionParagonPreloadRewardData",
                "SetFactionActive SetLegacyReputationsShown SetReputationSortType SetSelectedFaction",
                "SetWatchedFactionByID SetWatchedFactionByIndex ToggleFactionAtWar",
            },
        ["C_ResearchInfo"] =
            {
                "GetDigSitesForMap",
            },
        ["C_RestrictedActions"] =
            {
                "CheckAllowProtectedFunctions GetAddOnRestrictionState IsAddOnRestrictionActive",
            },
        ["C_Roleset"] =
            {
                "ApplyRolesetFilters GetActiveAllowedRolesets GetActiveBlockedRolesets",
            },
        ["C_ScenarioInfo"] =
            {
                "GetCriteriaInfo GetCriteriaInfoByStep GetDisplayInfo GetJailersTowerTypeString GetScenarioIconInfo",
                "GetScenarioInfo GetScenarioStepInfo GetTieredEntranceActiveSpells GetUnitCriteriaProgressValues",
                "IsTieredEntranceScenario",
            },
        ["C_ScrappingMachineUI"] =
            {
                "CloseScrappingMachine DropPendingScrapItemFromCursor GetCurrentPendingScrapItemLocationByIndex",
                "GetScrapSpellID GetScrappingMachineName HasScrappableItems RemoveAllScrapItems",
                "RemoveCurrentScrappingItem RemoveItemToScrap ScrapItems ValidateScrappingList",
            },
        ["C_ScriptedAnimations"] =
            {
                "GetAllScriptedAnimationEffects",
            },
        ["C_SeasonInfo"] =
            {
                "GetCurrentDisplaySeasonExpansion GetCurrentDisplaySeasonID GetTimeUntilCurrentPVPSeasonEnd",
            },
        ["C_Secrets"] =
            {
                "CanCompareUnitTokens GetPowerTypeSecrecy GetSpellAuraSecrecy GetSpellCastSecrecy",
                "GetSpellCooldownSecrecy HasSecretRestrictions ShouldActionCooldownBeSecret ShouldAurasBeSecret",
                "ShouldCooldownsBeSecret ShouldSpellAuraBeSecret ShouldSpellBookItemCooldownBeSecret",
                "ShouldSpellCooldownBeSecret ShouldTotemSlotBeSecret ShouldTotemSpellBeSecret",
                "ShouldUnitAuraIndexBeSecret ShouldUnitAuraInstanceBeSecret ShouldUnitAuraSlotBeSecret",
                "ShouldUnitComparisonBeSecret ShouldUnitHealthMaxBeSecret ShouldUnitIdentityBeSecret",
                "ShouldUnitPowerBeSecret ShouldUnitPowerMaxBeSecret ShouldUnitSpellCastBeSecret",
                "ShouldUnitSpellCastingBeSecret ShouldUnitStatsBeSecret ShouldUnitThreatStateBeSecret",
                "ShouldUnitThreatValuesBeSecret",
            },
        ["C_SecureTransfer"] =
            {
                "AcceptTrade Cancel CompleteHousingPurchase CompleteHousingVCPurchase GetHousingPurchaseCost",
                "GetHousingPurchaseQuantity GetHousingVCPurchaseProductID GetMailReceiveInfo GetMailSendInfo",
                "GetTradePartner SendMail ShouldShowTradeOfferWarning ShouldShowTradeRMTWarning TakeMailMoney",
            },
        ["C_SettingsUtil"] =
            {
                "NotifySettingsLoaded OpenSettingsPanel",
            },
        ["C_SkillInfo"] =
            {
                "AbandonSkill CollapseSkillHeader ExpandSkillHeader GetNumSkillLines GetSelectedSkill",
                "GetSkillLineInfo GetSkillLineInfoByID SetSelectedSkill",
            },
        ["C_SocialQueue"] =
            {
                "GetAllGroups GetConfig GetGroupForPlayer GetGroupInfo GetGroupMembers GetGroupQueues IsSystemEnabled",
                "IsSystemSupported RequestToJoin SignalToastDisplayed",
            },
        ["C_SocialRestrictions"] =
            {
                "AcknowledgeAgeVerificationRestriction AcknowledgeRegionalChatDisabled CanReceiveChat CanSendChat",
                "IsAgeVerificationRestricted IsAgeVerificationRestrictedMinor IsChatDisabled IsFriendsDisabled",
                "IsMuted IsSilenced IsSquelched SetChatDisabled",
            },
        ["C_SocialUI"] =
            {
                "IsSystemEnabled",
            },
        ["C_Soulbinds"] =
            {
                "ActivateSoulbind CanActivateSoulbind CanModifySoulbind CanResetConduitsInSoulbind",
                "CanSwitchActiveSoulbindTreeBranch CloseUI CommitPendingConduitsInSoulbind",
                "FindNodeIDActuallyInstalled FindNodeIDAppearingInstalled FindNodeIDPendingInstall",
                "FindNodeIDPendingUninstall GetActiveSoulbindID GetConduitCollection GetConduitCollectionCount",
                "GetConduitCollectionData GetConduitCollectionDataAtCursor GetConduitCollectionDataByVirtualID",
                "GetConduitDisplayed GetConduitHyperlink GetConduitIDPendingInstall GetConduitQuality GetConduitRank",
                "GetConduitSpellID GetInstalledConduitID GetNode GetSoulbindData GetSpecsAssignedToSoulbind GetTree",
                "HasAnyInstalledConduitInSoulbind HasAnyPendingConduits HasPendingConduitsInSoulbind",
                "IsConduitInstalled IsConduitInstalledInSoulbind IsItemConduitByItemInfo IsNodePendingModify",
                "IsUnselectedConduitPendingInSoulbind ModifyNode SelectNode UnmodifyNode",
            },
        ["C_Sound"] =
            {
                "GetSoundScaledVolume IsPlaying PlayItemSound PlaySound PlaySoundWithOptions PlayVocalErrorSound",
            },
        ["C_SpecializationInfo"] =
            {
                "CanPlayerUsePVPTalentUI CanPlayerUseTalentSpecUI CanPlayerUseTalentUI GetActiveSpecGroup",
                "GetAllClassIDs GetAllSelectedPvpTalentIDs GetClassIDFromSpecID GetCombatConfigIDForSpecGroup",
                "GetInspectSelectedPvpTalent GetInspectSpecialization GetNumSpecializationsForClassID",
                "GetPvpTalentAlertStatus GetPvpTalentInfo GetPvpTalentSlotInfo GetPvpTalentSlotUnlockLevel",
                "GetPvpTalentUnlockLevel GetSpecIDs GetSpecialization GetSpecializationInfo",
                "GetSpecializationMasterySpells GetSpellsDisplay GetTalentInfo HasPlayerEarnedATalentPoint",
                "IsInitialized IsPvpTalentLocked IsSpecSelectionEnabled MatchesCurrentSpecSet SetActiveSpecGroup",
                "SetPetSpecialization SetPvpTalentLocked SetSpecialization",
            },
        ["C_Spell"] =
            {
                "CancelAutoRepeatSpell CancelItemTempEnchantment CancelSpellByID DoesSpellExist EnableSpellRangeCheck",
                "GetAuraStatChanges GetBaseSpell GetDeadlyDebuffInfo GetItemCooldown",
                "GetItemModifiedAppearancesApplied GetLastCategoryCooldownSource GetMawPowerLinkBySpellID",
                "GetMawPowerRarityInfoBySpellID GetOverrideSpell GetSchoolString GetSpellAutoCast GetSpellCastCount",
                "GetSpellChargeDuration GetSpellCharges GetSpellCooldown GetSpellCooldownDuration GetSpellDescription",
                "GetSpellDescriptionForItemLocation GetSpellDisplayCount GetSpellIDForSpellIdentifier GetSpellInfo",
                "GetSpellLevelLearned GetSpellLink GetSpellLossOfControlCooldownDuration",
                "GetSpellLossOfControlCooldownInfo GetSpellMaxCumulativeAuraApplications GetSpellName",
                "GetSpellPowerCost GetSpellQueueWindow GetSpellSkillLineAbilityRank GetSpellSubtext GetSpellTexture",
                "GetSpellTradeSkillLink GetTargetSpellID GetVisibilityInfo IsActiveSpell IsAutoAttackSpell",
                "IsAutoRepeatSpell IsClassTalentSpell IsConsumableSpell IsCurrentSpell IsExternalDefensive",
                "IsPressHoldReleaseSpell IsPriorityAura IsPvPTalentSpell IsRangedAutoAttackSpell IsSelfBuff",
                "IsSpellCrowdControl IsSpellDataCached IsSpellDisabled IsSpellHarmful IsSpellHelpful IsSpellImportant",
                "IsSpellInRange IsSpellPassive IsSpellUsable PickupSpell PlaceTargetingSpellAtCursor",
                "RequestLoadSpellData SetSpellAutoCastEnabled SpellHasRange TargetSpellChecksItemCondition",
                "TargetSpellIsEnchanting TargetSpellJumpsUpgradeTrack TargetSpellReplacesBonusTree",
                "ToggleSpellAutoCast",
            },
        ["C_SpellActivationOverlay"] =
            {
                "IsSpellOverlayed",
            },
        ["C_SpellBook"] =
            {
                "AbortSpellIntro CastSpellBookItem ContainsAnyDisenchantSpell FindBaseSpellByID",
                "FindFlyoutSlotBySpellID FindSpellBookSlotForSpell FindSpellOverrideByID GetClassSkillLineInfo",
                "GetCurrentLevelSpells GetNumSpellBookSkillLines GetSkillLineIndexByID GetSpellBookItemAutoCast",
                "GetSpellBookItemCastCount GetSpellBookItemChargeDuration GetSpellBookItemCharges",
                "GetSpellBookItemCooldown GetSpellBookItemCooldownDuration GetSpellBookItemDescription",
                "GetSpellBookItemInfo GetSpellBookItemLevelLearned GetSpellBookItemLink",
                "GetSpellBookItemLossOfControlCooldownDuration GetSpellBookItemLossOfControlCooldownInfo",
                "GetSpellBookItemName GetSpellBookItemPowerCost GetSpellBookItemSkillLineIndex",
                "GetSpellBookItemTexture GetSpellBookItemTradeSkillLink GetSpellBookItemType",
                "GetSpellBookSkillLineInfo HasPetSpells IsAutoAttackSpellBookItem IsClassTalentSpellBookItem",
                "IsPvPTalentSpellBookItem IsRangedAutoAttackSpellBookItem IsSpellBookItemHarmful",
                "IsSpellBookItemHelpful IsSpellBookItemInRange IsSpellBookItemLooseFlyoutMember",
                "IsSpellBookItemLowRank IsSpellBookItemOffSpec IsSpellBookItemPassive IsSpellBookItemUsable",
                "IsSpellInSpellBook IsSpellKnown IsSpellKnownOrInSpellBook PickupSpellBookItem SetBarSlotFromIntro",
                "SetSpellBookItemAutoCastEnabled SpellBookItemHasRange ToggleSpellBookItemAutoCast",
            },
        ["C_SpellDiminish"] =
            {
                "GetAllSpellDiminishCategories GetSpellDiminishCategoryInfo IsSystemSupported",
                "ShouldTrackSpellDiminishCategory",
            },
        ["C_SplashScreen"] =
            {
                "AcknowledgeSplash CanViewSplashScreen RequestLatestSplashScreen SendSplashScreenActionLaunchedTelem",
                "SendSplashScreenCloseTelem",
            },
        ["C_StableInfo"] =
            {
                "BuyStableSlot ClosePetStables GetActivePetList GetAvailablePetSpecInfos GetNextStableSlotCost",
                "GetNumActivePets GetNumStablePets GetNumStableSlots GetStablePetFoodTypes GetStablePetInfo",
                "GetStabledPetList IsAtStableMaster IsBonusPetSlotAvailable IsPetFavorite PickupStablePet",
                "SetPetFavorite SetPetSlot",
            },
        ["C_StorePublic"] =
            {
                "DoesGroupHavePurchaseableProducts EventStoreUISetShown IsEnabled",
            },
        ["C_StringUtil"] =
            {
                "CreateAbbreviatedNumberFormatter CreateNumericRuleFormatter CreateSecondsFormatter",
                "EscapeDecimalNonPrintables EscapeLuaFormatString EscapeLuaPatterns EscapeQuotedCodes",
                "FloorToNearestString GetDefaultAbbreviationBreakpoints RemoveContiguousSpaces RoundToNearestString",
                "StripHyperlinks StripTextureMarkupForLooseFiles TruncateWhenZero WrapString",
            },
        ["C_SummonInfo"] =
            {
                "CancelSummon ConfirmSummon GetSummonConfirmAreaName GetSummonConfirmSummoner",
                "GetSummonConfirmTimeLeft GetSummonReason IsSummonSkippingStartExperience",
            },
        ["C_SuperTrack"] =
            {
                "ClearAllSuperTracked ClearSuperTrackedContent ClearSuperTrackedMapPin",
                "GetHighestPrioritySuperTrackingType GetSuperTrackedContent GetSuperTrackedItemName",
                "GetSuperTrackedMapPin GetSuperTrackedQuestID GetSuperTrackedVignette IsSuperTrackingAnything",
                "IsSuperTrackingContent IsSuperTrackingCorpse IsSuperTrackingMapPin IsSuperTrackingQuest",
                "IsSuperTrackingUserWaypoint SetSuperTrackedContent SetSuperTrackedMapPin SetSuperTrackedQuestID",
                "SetSuperTrackedUserWaypoint SetSuperTrackedVignette",
            },
        ["C_SwingTimer"] =
            {
                "EnableRangeCheck IsTargetWithinSwingRange",
            },
        ["C_System"] =
            {
                "GetFrameStack",
            },
        ["C_SystemVisibilityManager"] =
            {
                "IsSystemVisible",
            },
        ["C_TTSSettings"] =
            {
                "GetChannelEnabled GetCharacterSettingsSaved GetChatTypeEnabled GetSetting GetSpeechRate",
                "GetSpeechVolume GetVoiceOptionID GetVoiceOptionName MarkCharacterSettingsSaved SetChannelEnabled",
                "SetChannelKeyEnabled SetChatTypeEnabled SetDefaultSettings SetSetting SetSpeechRate SetSpeechVolume",
                "SetVoiceOption SetVoiceOptionName ShouldOverrideMessage",
            },
        ["C_TaskQuest"] =
            {
                "DoesMapShowTaskQuestObjectives GetQuestInfoByQuestID GetQuestLocation GetQuestProgressBarInfo",
                "GetQuestTimeLeftMinutes GetQuestTimeLeftSeconds GetQuestUIWidgetSetByType GetQuestZoneID",
                "GetQuestsOnMap GetThreatQuests IsActive RequestPreloadRewardData",
            },
        ["C_TaxiMap"] =
            {
                "GetAllTaxiNodes GetTaxiNodesForMap ShouldMapShowTaxiNodes",
            },
        ["C_Texture"] =
            {
                "ClearTitleIconTexture GetAtlasElementID GetAtlasElements GetAtlasExists GetAtlasID GetAtlasInfo",
                "GetFilenameFromFileDataID GetTitleIconTexture IsTitleIconTextureReady SetTitleIconTexture",
                "SetURLTexture",
            },
        ["C_Timer"] =
            {
                "After NewTicker NewTimedSignalMap NewTimer",
            },
        ["C_TimerunningUI"] =
            {
                "GetActiveTimerunningSeasonID",
            },
        ["C_TooltipComparison"] =
            {
                "CompareItem GetItemComparisonDelta GetItemComparisonInfo",
            },
        ["C_TooltipInfo"] =
            {
                "GetAchievementByID GetAction GetArtifactItem GetArtifactPowerByID GetAzeriteEssence",
                "GetAzeriteEssenceSlot GetAzeritePower GetBackpackToken GetBagItem GetBagItemChild GetBuybackItem",
                "GetCompanionPet GetConduit GetCurrencyByID GetCurrencyToken GetEnhancedConduit GetEquipmentSet",
                "GetExistingSocketGem GetGuildBankItem GetHeirloomByItemID GetHyperlink GetInboxItem",
                "GetInstanceLockEncountersComplete GetInventoryItem GetInventoryItemByID GetItemByGUID GetItemByID",
                "GetItemByItemModifiedAppearanceID GetItemInteractionItem GetItemKey GetLFGDungeonReward",
                "GetLFGDungeonShortageReward GetLootCurrency GetLootItem GetLootRollItem GetMerchantCostItem",
                "GetMerchantItem GetMinimapMouseover GetMountBySpellID GetOutfit GetOwnedItemByID GetPetAction",
                "GetPossession GetPvpBrawl GetPvpTalent GetQuestCurrency GetQuestItem GetQuestLogCurrency",
                "GetQuestLogItem GetQuestLogSpecialItem GetQuestPartyProgress GetRecipeRankInfo GetRecipeReagentItem",
                "GetRecipeResultItem GetRecipeResultItemForOrder GetRuneforgeResultItem GetSendMailItem GetShapeshift",
                "GetSlottedKeystone GetSocketGem GetSocketedItem GetSocketedRelic GetSpellBookItem GetSpellByID",
                "GetTalent GetTotem GetToyByItemID GetTradePlayerItem GetTradeTargetItem GetTrainerService",
                "GetTraitEntry GetUnit GetUnitAura GetUnitAuraByAuraInstanceID GetUnitBuff",
                "GetUnitBuffByAuraInstanceID GetUnitDebuff GetUnitDebuffByAuraInstanceID GetUpgradeItem",
                "GetWeeklyReward GetWorldCursor GetWorldLootObject",
            },
        ["C_ToyBoxInfo"] =
            {
                "ClearFanfare HasAnyToy IsToySourceValid IsUsingDefaultFilters NeedsFanfare SetDefaultFilters",
            },
        ["C_TradeInfo"] =
            {
                "AddTradeMoney PickupTradeMoney SetTradeMoney ShouldShowTradeOfferWarning",
            },
        ["C_TradeSkillUI"] =
            {
                "CanStoreEnchantInItem CanTradeSkillShowCraftingUI CancelProfessionRespec CheckRespecNPC",
                "CloseTradeSkill ConfirmProfessionRespec CraftEnchant CraftRecipe CraftSalvage",
                "DoesRecraftingRecipeAcceptItem GetAllProfessionTradeSkillLines GetBaseProfessionInfo",
                "GetChildProfessionInfo GetChildProfessionInfos GetConcentrationCurrencyID GetCraftableCount",
                "GetCraftingOperationInfo GetCraftingOperationInfoForOrder GetCraftingReagentBonusText",
                "GetCraftingTargetItems GetDependentReagents GetEnchantItems GetFactionSpecificOutputItem",
                "GetGatheringOperationInfo GetHideUnownedFlags GetItemCraftedQualityByItemInfo",
                "GetItemCraftedQualityInfo GetItemReagentQualityByItemInfo GetItemReagentQualityInfo",
                "GetItemSlotModifications GetItemSlotModificationsForOrder GetOriginalCraftRecipeID",
                "GetProfessionByInventorySlot GetProfessionChildSkillLineID GetProfessionForCursorItem",
                "GetProfessionInfoByRecipeID GetProfessionInfoBySkillLineID GetProfessionInventorySlots",
                "GetProfessionNameForSkillLineAbility GetProfessionSkillLineID GetProfessionSlots GetProfessionSpells",
                "GetQualitiesForRecipe GetReagentDifficultyText GetReagentSlotStatus GetRecipeDescription",
                "GetRecipeInfo GetRecipeInfoForSkillLineAbility GetRecipeItemQualityInfo GetRecipeOutputItemData",
                "GetRecipeQualityItemIDs GetRecipeQualityReagentLink GetRecipeRequirements GetRecipeSchematic",
                "GetRecipesTracked GetRecraftItems GetRecraftRemovalWarnings GetRemainingRecasts GetSalvagableItemIDs",
                "GetShowLearned GetShowUnlearned GetSkillLineForGear GetSourceTypeFilter GetTradeSkillDisplayName",
                "HasFavoriteOrderRecipes HasNoReagentCost IsEnchantTargetValid IsGuildTradeSkillsEnabled",
                "IsNPCCrafting IsNearProfessionSpellFocus IsOriginalCraftRecipeLearned IsRecipeFirstCraft",
                "IsRecipeInBaseSkillLine IsRecipeInSkillLine IsRecipeProfessionLearned IsRecipeTracked",
                "IsRecraftItemEquipped IsRecraftReagentValid IsRuneforging OpenRecipe OpenTradeSkill",
                "RecraftLimitCategoryValid RecraftRecipe RecraftRecipeForOrder SetOnlyShowAvailableForOrders",
                "SetProfessionChildSkillLineID SetRecipeTracked SetShowLearned SetShowUnlearned SetSourceTypeFilter",
            },
        ["C_Trainer"] =
            {
                "GetCategorizeTrainerUI GetTrainerType SetCategorizeTrainerUI",
            },
        ["C_Traits"] =
            {
                "CanEditConfig CanPurchaseRank CanRefundRank CascadeRepurchaseRanks ClearCascadeRepurchaseHistory",
                "CloseTraitSystemInteraction CommitConfig ConfigHasStagedChanges GenerateImportString",
                "GenerateInspectImportString GetConditionInfo GetConfigIDBySystemID GetConfigIDByTreeID GetConfigInfo",
                "GetConfigVariationID GetConfigsByType GetDefinitionInfo GetEntryInfo GetGroupCurrencyInfo",
                "GetGroupDisplayInfoByTreeID GetIncreasedTraitData GetLoadoutSerializationVersion",
                "GetMaxAvailableTraitCurrency GetNodeCost GetNodeInfo GetStagedChanges GetStagedChangesCost",
                "GetSubTreeInfo GetSystemIDByTreeID GetTraitCurrencyForAchievement GetTraitCurrencyInfo",
                "GetTraitDescription GetTraitSystemFlags GetTraitSystemWidgetSetID GetTreeCurrencyInfo GetTreeHash",
                "GetTreeInfo GetTreeNodes HasValidInspectData IsReadyForCommit PurchaseAllRanks PurchaseRank",
                "RefundAllRanks RefundRank ResetTree ResetTreeByCurrency RollbackConfig SetSelection StageConfig",
                "TalentTestUnlearnSpells TryPurchaseAllRanks TryPurchaseToNode TryRefundToNode",
            },
        ["C_Transmog"] =
            {
                "CanHaveSecondaryAppearanceForSlotID ExtractTransmogIDList GetAllSetAppearancesByID",
                "GetItemIDForSource GetSlotForInventoryType GetSlotVisualInfo IsAtTransmogNPC",
            },
        ["C_TransmogCollection"] =
            {
                "AccountCanCollectSource AreAllCollectionTypeFiltersChecked AreAllSourceTypeFiltersChecked",
                "CanAppearanceHaveIllusion ClearNewAppearance ClearSearch DeleteCustomSet EndSearch",
                "GetAllAppearanceSources GetAllFactionsShown GetAllRacesShown GetAppearanceCameraID",
                "GetAppearanceCameraIDBySource GetAppearanceInfoBySource GetAppearanceSourceDrops",
                "GetAppearanceSourceInfo GetAppearanceSources GetArtifactAppearanceStrings GetCategoryAppearances",
                "GetCategoryCollectedCount GetCategoryForItem GetCategoryInfo GetCategoryTotal GetClassFilter",
                "GetCollectedShown GetCustomSetHyperlinkFromItemTransmogInfoList GetCustomSetInfo",
                "GetCustomSetItemTransmogInfoList GetCustomSets GetFallbackWeaponAppearance",
                "GetFilteredCategoryCollectedCount GetFilteredCategoryTotal GetIllusionInfo GetIllusionStrings",
                "GetIllusions GetInspectItemTransmogInfoList GetIsAppearanceFavorite GetItemInfo",
                "GetItemTransmogInfoListFromCustomSetHyperlink GetLatestAppearance GetNumMaxCustomSets",
                "GetNumTransmogSources GetPairedArtifactAppearance GetSourceIcon GetSourceInfo GetSourceItemID",
                "GetSourceRequiredHoliday GetUncollectedShown GetValidAppearanceSourcesForClass HasAnyAppearance",
                "HasFavorites IsAppearanceHiddenVisual IsCategoryValidForItem IsNewAppearance IsSearchDBLoading",
                "IsSearchInProgress IsSourceTypeFilterChecked IsSpellItemEnchantmentHiddenVisual",
                "IsUsingDefaultFilters IsValidCustomSetName IsValidTransmogSource ModifyCustomSet NewCustomSet",
                "PlayerCanCollectSource PlayerHasTransmog PlayerHasTransmogByItemInfo",
                "PlayerHasTransmogItemModifiedAppearance PlayerKnowsSource RenameCustomSet SearchProgress SearchSize",
                "SetAllCollectionTypeFilters SetAllFactionsShown SetAllRacesShown SetAllSourceTypeFilters",
                "SetClassFilter SetCollectedShown SetDefaultFilters SetIsAppearanceFavorite SetSearch",
                "SetSearchAndFilterCategory SetSourceTypeFilter SetUncollectedShown UpdateUsableAppearances",
            },
        ["C_TransmogOutfitInfo"] =
            {
                "AddNewOutfit CanPlayerTransmogSlot ChangeDisplayedOutfit ChangeToOutfit ChangeViewedOutfit",
                "ClearAllPendingSituations ClearAllPendingTransmogs ClearDisplayedOutfit ClearOutfit",
                "CommitAndApplyAllPending CommitOutfitInfo CommitPendingSituations GetActiveOutfitID",
                "GetAllSlotLocationInfo GetAllTransmogOutfitOptionSheatheCategoryInfo",
                "GetCollectionInfoForSlotAndOption GetCurrentlyViewedOutfitID GetEquippedSlotOptionFromTransmogSlot",
                "GetIllusionDefaultIMAIDForCollectionType GetItemModifiedAppearanceEffectiveCategory",
                "GetLinkedSlotInfo GetMaxNumberOfTotalOutfitsForSource GetMaxNumberOfUsableOutfits GetNextOutfitCost",
                "GetNumberOfOutfitsUnlockedForSource GetOptionsForSlot GetOutfitInfo GetOutfitInfoByName",
                "GetOutfitInfoByPlayerFacingIndex GetOutfitSituation GetOutfitSituationsEnabled GetOutfitsInfo",
                "GetPendingTransmogCost GetSecondarySlotState GetSetSourcesForSlot GetSlotGroupInfo",
                "GetSourceIDsForSlot GetTransmogOutfitSlotForInventoryType GetTransmogOutfitSlotFromInventorySlot",
                "GetUISituationCategoriesAndOptions GetUnassignedAtlasForSlot GetUnassignedDisplayAtlasForSlot",
                "GetViewedOutfitSlotInfo HasPendingOutfitSituations HasPendingOutfitTransmogs InTransmogEvent",
                "IsEquippedGearOutfitDisplayed IsEquippedGearOutfitLocked IsLockedOutfit IsSlotWeaponSlot",
                "IsTransmogEnabled IsUsableDiscountAvailable IsValidTransmogOutfitName PickupOutfit",
                "ResetOutfitSituations RevertPendingTransmog SetOutfitSituationsEnabled SetOutfitToCustomSet",
                "SetOutfitToOutfit SetOutfitToSet SetPendingTransmog SetPendingTransmogSheatheCategory",
                "SetSecondarySlotState SetViewedOptionForSlot SlotHasSecondary TransmogEventActive",
                "UpdatePendingSituation",
            },
        ["C_TransmogSets"] =
            {
                "ClearLatestSource ClearNewSource ClearSetNewSourcesForSlot GetAllSets GetAllSourceIDs",
                "GetAvailableSets GetBaseSetID GetBaseSets GetBaseSetsFilter GetCameraIDs GetFilteredBaseSetsCounts",
                "GetFullBaseSetsCounts GetIsFavorite GetLatestSource GetSetInfo GetSetNewSources",
                "GetSetPrimaryAppearances GetSetsContainingSourceID GetSetsFilter GetSourceIDsForSlot",
                "GetSourcesForSlot GetTransmogSetsClassFilter GetUsableSets GetValidBaseSetsCountsForCharacter",
                "GetValidClassForSet GetVariantSets HasAnyValidSets HasAvailableSets HasUsableSets IsBaseSetCollected",
                "IsNewSource IsSetVisible IsUsingDefaultBaseSetsFilters IsUsingDefaultSetsFilters SetBaseSetsFilter",
                "SetDefaultBaseSetsFilters SetDefaultSetsFilters SetHasNewSources SetHasNewSourcesForSlot",
                "SetIsFavorite SetSetsFilter SetTransmogSetsClassFilter",
            },
        ["C_Tutorial"] =
            {
                "AbandonTutorialArea GetCombatEventInfo ReturnToTutorialArea SendTutorialStartButtonTelem",
            },
        ["C_UI"] =
            {
                "DoesAnyDisplayHaveNotch GetTopLeftNotchSafeRegion GetTopRightNotchSafeRegion GetUIParent",
                "GetWorldFrame Reload ShouldUIParentAvoidNotch",
            },
        ["C_UIColor"] =
            {
                "GetColors",
            },
        ["C_UIFileAsset"] =
            {
                "GetFileID IsKnownFile IsLooseFile",
            },
        ["C_UIWidgetManager"] =
            {
                "GetAllWidgetsBySetID GetBelowMinimapWidgetSetID GetBulletTextListWidgetVisualizationInfo",
                "GetButtonHeaderWidgetVisualizationInfo GetCaptureBarWidgetVisualizationInfo",
                "GetCaptureZoneVisualizationInfo GetDiscreteProgressStepsVisualizationInfo",
                "GetDoubleIconAndTextWidgetVisualizationInfo GetDoubleStateIconRowVisualizationInfo",
                "GetDoubleStatusBarWidgetVisualizationInfo GetFillUpFramesWidgetVisualizationInfo",
                "GetHorizontalCurrenciesWidgetVisualizationInfo GetIconAndTextWidgetVisualizationInfo",
                "GetIconTextAndBackgroundWidgetVisualizationInfo GetIconTextAndCurrenciesWidgetVisualizationInfo",
                "GetItemDisplayVisualizationInfo GetMapPinAnimationWidgetVisualizationInfo",
                "GetObjectiveTrackerWidgetSetID GetPowerBarWidgetSetID GetPreyHuntProgressWidgetVisualizationInfo",
                "GetScenarioHeaderCurrenciesAndBackgroundWidgetVisualizationInfo",
                "GetScenarioHeaderDelvesWidgetVisualizationInfo GetScenarioHeaderTimerWidgetVisualizationInfo",
                "GetSpacerVisualizationInfo GetSpellDisplayVisualizationInfo",
                "GetStackedResourceTrackerWidgetVisualizationInfo GetStatusBarWidgetVisualizationInfo",
                "GetTextColumnRowVisualizationInfo GetTextWithStateWidgetVisualizationInfo",
                "GetTextWithSubtextWidgetVisualizationInfo GetTextureAndTextRowVisualizationInfo",
                "GetTextureAndTextVisualizationInfo GetTextureWithAnimationVisualizationInfo GetTopCenterWidgetSetID",
                "GetTugOfWarWidgetVisualizationInfo GetUnitPowerBarWidgetVisualizationInfo GetWidgetSetInfo",
                "GetZoneControlVisualizationInfo RegisterUnitForWidgetUpdates SetProcessingUnit SetProcessingUnitGuid",
                "UnregisterUnitForWidgetUpdates",
            },
        ["C_UnitAuras"] =
            {
                "AddAuraSound AddBlockedAura AddPrivateAuraAnchor AuraIsBigDefensive AuraIsPrivate",
                "CancelAuraByInstanceID ClearBlockedAuras DoesAuraHaveExpirationTime GetAuraApplicationDisplayCount",
                "GetAuraBaseDuration GetAuraCasterGUID GetAuraDataByAuraInstanceID GetAuraDataByIndex",
                "GetAuraDataBySlot GetAuraDataBySpellName GetAuraDispelTypeColor GetAuraDuration GetAuraSlots",
                "GetBuffDataByIndex GetCooldownAuraBySpellID GetDebuffDataByIndex GetGroupBuffVisualAlerts",
                "GetHiddenGroupBuffs GetPlayerAuraBySpellID GetRefreshCarryOverDuration GetRefreshExtendedDuration",
                "GetUnitAuraBySpellID GetUnitAuraInstanceIDs GetUnitAuras IsAuraFilteredOutByInstanceID",
                "RemoveAuraSound RemovePrivateAuraAnchor ResetAuraDataProvider SetGroupBuffVisualAlerts",
                "SetHiddenGroupBuffs SetPrivateWarningTextAnchor SwitchAuraDataProvider WantsAlteredForm",
            },
        ["C_UserFeedback"] =
            {
                "SubmitBug SubmitSuggestion",
            },
        ["C_VideoOptions"] =
            {
                "AreHighResTexturesAvailable GetCurrentGameWindowSize GetDefaultGameWindowSize GetGameWindowSizes",
                "GetGxAdapterInfo IsLinearEnabledOnStart IsOutlineModeSupported IsPBRWaterSupported",
                "IsSecondaryLightingSupported IsSpellVisualDensitySystemSupported SetGameWindowSize",
            },
        ["C_VignetteInfo"] =
            {
                "FindBestUniqueVignette GetHealthPercent GetRecommendedGroupSize GetVignetteInfo GetVignettePosition",
                "GetVignettes",
            },
        ["C_VoiceChat"] =
            {
                "ActivateChannel ActivateChannelTranscription BeginLocalCapture CanAccessSettings",
                "CanPlayerUseVoiceChat CreateChannel DeactivateChannel DeactivateChannelTranscription EndLocalCapture",
                "GetActiveChannelID GetActiveChannelType GetActiveVoiceProviderID GetAvailableInputDevices",
                "GetAvailableOutputDevices GetChannel GetChannelForChannelType GetChannelForCommunityStream",
                "GetCommunicationMode GetCurrentVoiceChatConnectionStatusCode GetInputVolume",
                "GetJoinClubVoiceChannelError GetLocalPlayerActiveChannelMemberInfo GetLocalPlayerMemberID",
                "GetMasterVolumeScale GetMemberGUID GetMemberID GetMemberInfo GetMemberName GetMemberVolume",
                "GetOutputVolume GetPTTButtonPressedState GetProcesses GetPushToTalkBinding GetRemoteTtsVoices",
                "GetTtsVoices GetVADSensitivity IsChannelJoinPending IsDeafened IsEnabled IsLoggedIn",
                "IsMemberLocalPlayer IsMemberMuted IsMemberMutedForAll IsMemberSilenced IsMuted IsParentalDisabled",
                "IsParentalMuted IsPlayerUsingVoice IsSilenced IsSpeakForMeActive IsSpeakForMeAllowed IsTranscribing",
                "IsTranscriptionAllowed IsVoiceChatConnected LeaveChannel Login Logout MarkChannelsDiscovered",
                "RequestJoinAndActivateCommunityStreamChannel RequestJoinChannelByChannelType",
                "RestoreActiveVoiceProvider SetActiveVoiceProvider SetCommunicationMode SetDeafened SetInputDevice",
                "SetInputVolume SetMasterVolumeScale SetMemberMuted SetMemberVolume SetMuted SetOutputDevice",
                "SetOutputVolume SetPortraitTexture SetPushToTalkBinding SetVADSensitivity ShouldDiscoverChannels",
                "SpeakRemoteTextSample SpeakText StopSpeakingText ToggleDeafened ToggleMemberMuted ToggleMuted",
            },
        ["C_WarbandScene"] =
            {
                "GetRandomEntryID GetWarbandSceneEntry HasWarbandScene IsFavorite SearchWarbandSceneEntries",
                "SetFavorite WarbandScenesAvailable",
            },
        ["C_Weather"] =
            {
                "GetCurrentWeather",
            },
        ["C_WeeklyRewards"] =
            {
                "AreRewardsForCurrentRewardPeriod CanClaimRewards ClaimReward CloseInteraction GetActivities",
                "GetActivityEncounterInfo GetConquestWeeklyProgress GetDifficultyIDForActivityTier",
                "GetExampleRewardItemHyperlinks GetItemHyperlink GetNextActivitiesIncrease GetNextMythicPlusIncrease",
                "GetNumCompletedDungeonRuns GetSortedProgressForActivity HasAvailableRewards HasGeneratedRewards",
                "HasInteraction IsWeeklyChestRetired OnUIInteract ShouldShowFinalRetirementMessage",
                "ShouldShowRetirementMessage",
            },
        ["C_WorldLootObject"] =
            {
                "DoesSlotMatchInventoryType GetWorldLootObjectDistanceSquared GetWorldLootObjectInfo",
                "GetWorldLootObjectInfoByGUID IsWorldLootObject IsWorldLootObjectByGUID IsWorldLootObjectInRange",
                "OnWorldLootObjectClick",
            },
        ["C_WorldSafeLocsUIInternal"] =
            {
                "GetWorldSafeLocs",
            },
        ["C_WowSurvey"] =
            {
                "OpenSurvey TriggerSurveyServe",
            },
        ["C_WowTokenUI"] =
            {
                "ShouldDisplayInAuctionHouse StartTokenSell",
            },
        ["C_XMLUtil"] =
            {
                "GetTemplateInfo GetTemplates",
            },
        ["C_ZoneAbility"] =
            {
                "GetActiveAbilities GetZoneAbilityIcon",
            },
        ["math"] =
            {
                "clamp isfinite isinf isnan lerp normalize remap round saturate sign wrap",
            },
        ["string"] =
            {
                "contains endswith ltrim rtrim startswith trim",
            },
        ["table"] =
            {
                "contains count create freeze getcountinfo indexof isempty isfrozen keys removeunordered removevalue",
                "values",
            },
    },
    events =
        {
            "ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED ACCOUNT_CVARS_LOADED ACCOUNT_MONEY",
            "ACCOUNT_STORE_CURRENCY_AVAILABLE_UPDATED ACCOUNT_STORE_FRONT_UPDATED ACCOUNT_STORE_ITEM_INFO_UPDATED",
            "ACCOUNT_STORE_TRANSACTION_ERROR ACHIEVEMENT_EARNED ACHIEVEMENT_PLAYER_NAME",
            "ACHIEVEMENT_SEARCH_UPDATED ACTIONBAR_HIDEGRID ACTIONBAR_PAGE_CHANGED ACTIONBAR_SHOWGRID",
            "ACTIONBAR_SHOW_BOTTOMLEFT ACTIONBAR_SLOT_CHANGED ACTIONBAR_UPDATE_COOLDOWN ACTIONBAR_UPDATE_STATE",
            "ACTIONBAR_UPDATE_USABLE ACTION_RANGE_CHECK_UPDATE ACTION_USABLE_CHANGED ACTION_WILL_BIND_ITEM",
            "ACTIVATE_GLYPH ACTIVE_COMBAT_CONFIG_CHANGED ACTIVE_DELVE_DATA_UPDATE ACTIVE_GAME_MODE_UPDATED",
            "ACTIVE_PLAYER_SPECIALIZATION_CHANGED ACTIVE_TALENT_GROUP_CHANGED ADAPTER_LIST_CHANGED",
            "ADDONS_UNLOADING ADDON_ACTION_BLOCKED ADDON_ACTION_FORBIDDEN ADDON_LOADED",
            "ADDON_RESTRICTION_STATE_CHANGED ADD_NEIGHBORHOOD_CHARTER_SIGNATURE ADVENTURE_MAP_CLOSE",
            "ADVENTURE_MAP_OPEN ADVENTURE_MAP_QUEST_UPDATE ADVENTURE_MAP_UPDATE_INSETS ADVENTURE_MAP_UPDATE_POIS",
            "AJ_DUNGEON_ACTION AJ_OPEN AJ_OPEN_COLLECTIONS_ACTION AJ_PVE_LFG_ACTION AJ_PVP_ACTION",
            "AJ_PVP_LFG_ACTION AJ_PVP_RBG_ACTION AJ_PVP_SKIRMISH_ACTION AJ_PVP_SPECIAL_BG_ACTION",
            "AJ_PVP_TRAINING_GROUNDS_ACTION AJ_QUEST_LOG_OPEN AJ_RAID_ACTION AJ_REFRESH_DISPLAY",
            "AJ_REWARD_DATA_RECEIVED ALERT_AGE_VERIFICATION_RESTRICTED ALERT_REGIONAL_CHAT_DISABLED",
            "ALLIED_RACE_CLOSE ALLIED_RACE_OPEN ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED ANIMA_DIVERSION_CLOSE",
            "ANIMA_DIVERSION_OPEN ANIMA_DIVERSION_TALENT_UPDATED ARCHAEOLOGY_CLOSED ARCHAEOLOGY_FIND_COMPLETE",
            "ARCHAEOLOGY_SURVEY_CAST ARCHAEOLOGY_TOGGLE AREA_POIS_UPDATED AREA_SPIRIT_HEALER_IN_RANGE",
            "AREA_SPIRIT_HEALER_OUT_OF_RANGE ARENA_COOLDOWNS_UPDATE ARENA_CROWD_CONTROL_SPELL_UPDATE",
            "ARENA_OPPONENT_UPDATE ARENA_PREP_OPPONENT_SPECIALIZATIONS ARENA_SEASON_WORLD_STATE ARTIFACT_CLOSE",
            "ARTIFACT_DIGSITE_COMPLETE ARTIFACT_ENDGAME_REFUND ARTIFACT_RELIC_FORGE_CLOSE",
            "ARTIFACT_RELIC_FORGE_PREVIEW_RELIC_CHANGED ARTIFACT_RELIC_FORGE_UPDATE ARTIFACT_RELIC_INFO_RECEIVED",
            "ARTIFACT_RESPEC_PROMPT ARTIFACT_TIER_CHANGED ARTIFACT_UPDATE ARTIFACT_XP_UPDATE",
            "ASSISTED_COMBAT_ACTION_SPELL_CAST AUCTION_CANCELED AUCTION_HOUSE_AUCTIONS_EXPIRED",
            "AUCTION_HOUSE_AUCTION_CREATED AUCTION_HOUSE_BROWSE_FAILURE AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
            "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED AUCTION_HOUSE_CLOSED AUCTION_HOUSE_DISABLED",
            "AUCTION_HOUSE_FAVORITES_UPDATED AUCTION_HOUSE_ITEM_DELIVERY_DELAY_UPDATE",
            "AUCTION_HOUSE_NEW_BID_RECEIVED AUCTION_HOUSE_NEW_RESULTS_RECEIVED AUCTION_HOUSE_POST_ERROR",
            "AUCTION_HOUSE_POST_WARNING AUCTION_HOUSE_PURCHASE_COMPLETED AUCTION_HOUSE_SCRIPT_DEPRECATED",
            "AUCTION_HOUSE_SHOW AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION AUCTION_HOUSE_SHOW_ERROR",
            "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION AUCTION_HOUSE_SHOW_NOTIFICATION",
            "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED",
            "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED AUCTION_HOUSE_THROTTLED_MESSAGE_SENT",
            "AUCTION_HOUSE_THROTTLED_SYSTEM_READY AUCTION_MULTISELL_FAILURE AUCTION_MULTISELL_START",
            "AUCTION_MULTISELL_UPDATE AURA_DATA_PROVIDER_SWITCH AUTOFOLLOW_BEGIN AUTOFOLLOW_END",
            "AVAILABLE_GAME_MODES_UPDATED AVATAR_LIST_UPDATED AVOIDANCE_UPDATE",
            "AZERITE_EMPOWERED_ITEM_EQUIPPED_STATUS_CHANGED AZERITE_EMPOWERED_ITEM_LOOTED",
            "AZERITE_EMPOWERED_ITEM_SELECTION_UPDATED AZERITE_ESSENCE_ACTIVATED AZERITE_ESSENCE_ACTIVATION_FAILED",
            "AZERITE_ESSENCE_CHANGED AZERITE_ESSENCE_FORGE_CLOSE AZERITE_ESSENCE_FORGE_OPEN",
            "AZERITE_ESSENCE_MILESTONE_UNLOCKED AZERITE_ESSENCE_UPDATE AZERITE_ITEM_ENABLED_STATE_CHANGED",
            "AZERITE_ITEM_EXPERIENCE_CHANGED AZERITE_ITEM_POWER_LEVEL_CHANGED BAG_CLOSED BAG_CONTAINER_UPDATE",
            "BAG_NEW_ITEMS_UPDATED BAG_OPEN BAG_OVERFLOW_WITH_FULL_INVENTORY BAG_SLOT_FLAGS_UPDATED BAG_UPDATE",
            "BAG_UPDATE_COOLDOWN BAG_UPDATE_DELAYED BANKFRAME_CLOSED BANKFRAME_OPENED BANK_BAG_SLOT_FLAGS_UPDATED",
            "BANK_TABS_CHANGED BANK_TAB_SETTINGS_UPDATED BARBER_SHOP_APPEARANCE_APPLIED",
            "BARBER_SHOP_CAMERA_VALUES_UPDATED BARBER_SHOP_CLOSE BARBER_SHOP_COST_UPDATE",
            "BARBER_SHOP_FORCE_CUSTOMIZATIONS_UPDATE BARBER_SHOP_OPEN BARBER_SHOP_RESULT BATTLEFIELDS_CLOSED",
            "BATTLEFIELDS_SHOW BATTLEFIELD_AUTO_QUEUE BATTLEFIELD_AUTO_QUEUE_EJECT BATTLEFIELD_QUEUE_TIMEOUT",
            "BATTLEGROUND_OBJECTIVES_UPDATE BATTLEGROUND_POINTS_UPDATE BATTLEPET_FORCE_NAME_DECLENSION",
            "BATTLE_NET_FRIEND_TAG_ENABLED_STATUS_UPDATED",
            "BATTLE_NET_TITLE_FRIEND_CUSTOM_NAME_ENABLED_STATUS_UPDATED BATTLE_PET_CURSOR_CLEAR",
            "BC_26_COLD_SWAP_FEATURE_ENABLED_CHANGED BC_26_EXPERIENCE_CHANGED BEHAVIORAL_NOTIFICATION",
            "BIDS_UPDATED BID_ADDED BINDINGS_LOADED BIND_ENCHANT BLACK_MARKET_BID_RESULT BLACK_MARKET_CLOSE",
            "BLACK_MARKET_ITEM_UPDATE BLACK_MARKET_OPEN BLACK_MARKET_OUTBID BLACK_MARKET_UNAVAILABLE",
            "BLACK_MARKET_WON BNET_REQUEST_INVITE_CONFIRMATION BN_BLOCK_FAILED_TOO_MANY BN_BLOCK_LIST_UPDATED",
            "BN_CHAT_MSG_ADDON BN_CHAT_WHISPER_UNDELIVERABLE BN_CONNECTED BN_CUSTOM_MESSAGE_CHANGED",
            "BN_CUSTOM_MESSAGE_LOADED BN_DISCONNECTED BN_FRIEND_ACCOUNT_OFFLINE BN_FRIEND_ACCOUNT_ONLINE",
            "BN_FRIEND_INFO_CHANGED BN_FRIEND_INVITE_ADDED BN_FRIEND_INVITE_LIST_INITIALIZED",
            "BN_FRIEND_INVITE_REMOVED BN_FRIEND_LIST_SIZE_CHANGED BN_INFO_CHANGED BN_REQUEST_FOF_SUCCEEDED",
            "BONUS_ROLL_ACTIVATE BONUS_ROLL_DEACTIVATE BONUS_ROLL_FAILED BONUS_ROLL_RESULT BONUS_ROLL_STARTED",
            "BOSS_KILL BULK_PURCHASE_RESULT_RECEIVED BULK_REFUND_RESULT_RECEIVED B_NET_NEIGHBORHOOD_LIST_UPDATED",
            "CALENDAR_ACTION_PENDING CALENDAR_CLOSE_EVENT CALENDAR_EVENT_ALARM CALENDAR_NEW_EVENT",
            "CALENDAR_OPEN_EVENT CALENDAR_UPDATE_ERROR CALENDAR_UPDATE_ERROR_WITH_COUNT",
            "CALENDAR_UPDATE_ERROR_WITH_PLAYER_NAME CALENDAR_UPDATE_EVENT CALENDAR_UPDATE_EVENT_LIST",
            "CALENDAR_UPDATE_GUILD_EVENTS CALENDAR_UPDATE_INVITE_LIST CALENDAR_UPDATE_PENDING_INVITES",
            "CANCEL_ALL_LOOT_ROLLS CANCEL_GLYPH_CAST CANCEL_LOOT_ROLL CANCEL_NEIGHBORHOOD_INVITE_RESPONSE",
            "CANCEL_PLAYER_COUNTDOWN CANCEL_SUMMON CAN_LOCAL_WHISPER_TARGET_RESPONSE",
            "CAN_PLAYER_SPEAK_LANGUAGE_CHANGED CAPTUREFRAMES_FAILED CAPTUREFRAMES_SUCCEEDED",
            "CATALOG_SHOP_ADD_PENDING_PRODUCT CATALOG_SHOP_DATA_REFRESH CATALOG_SHOP_DISABLED",
            "CATALOG_SHOP_FETCH_FAILURE CATALOG_SHOP_FETCH_SUCCESS CATALOG_SHOP_OPEN_SIMPLE_CHECKOUT",
            "CATALOG_SHOP_PURCHASE_SUCCESS CATALOG_SHOP_REBUILD_SCROLL_BOX CATALOG_SHOP_REFUNDABLE_DECORS_UPDATED",
            "CATALOG_SHOP_REMOVE_PENDING_PRODUCT CATALOG_SHOP_RESULT_ERROR CATALOG_SHOP_SPECIFIC_PRODUCT_REFRESH",
            "CATALOG_SHOP_VIRTUAL_CURRENCY_BALANCE_UPDATE CATALOG_SHOP_VIRTUAL_CURRENCY_BALANCE_UPDATE_FAILURE",
            "CAUTIONARY_CHANNEL_MESSAGE CAUTIONARY_CHAT_MESSAGE CEMETERY_PREFERENCE_UPDATED",
            "CHALLENGE_MODE_COMPLETED CHALLENGE_MODE_COMPLETED_REWARDS CHALLENGE_MODE_DEATH_COUNT_UPDATED",
            "CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN CHALLENGE_MODE_KEYSTONE_SLOTTED",
            "CHALLENGE_MODE_LEADERBOARD_RESULT CHALLENGE_MODE_LEADERS_UPDATE CHALLENGE_MODE_LEAVER_TIMER_ENDED",
            "CHALLENGE_MODE_LEAVER_TIMER_STARTED CHALLENGE_MODE_MAPS_UPDATE CHALLENGE_MODE_MEMBER_INFO_UPDATED",
            "CHALLENGE_MODE_NEW_RECORD CHALLENGE_MODE_RESET CHALLENGE_MODE_START CHANNEL_COUNT_UPDATE",
            "CHANNEL_FLAGS_UPDATED CHANNEL_INVITE_REQUEST CHANNEL_LEFT CHANNEL_PASSWORD_REQUEST",
            "CHANNEL_ROSTER_UPDATE CHANNEL_UI_UPDATE CHARACTER_ITEM_FIXUP_NOTIFICATION CHARACTER_POINTS_CHANGED",
            "CHARACTER_UPGRADE_SPELL_TIER_SET CHAT_COMBAT_MSG_ARENA_POINTS_GAIN CHAT_DISABLED_CHANGED",
            "CHAT_DISABLED_CHANGE_FAILED CHAT_LOGGING_CHANGED CHAT_MSG_ACHIEVEMENT CHAT_MSG_ADDON",
            "CHAT_MSG_ADDON_LOGGED CHAT_MSG_AFK CHAT_MSG_BG_SYSTEM_ALLIANCE CHAT_MSG_BG_SYSTEM_HORDE",
            "CHAT_MSG_BG_SYSTEM_NEUTRAL CHAT_MSG_BN CHAT_MSG_BN_INLINE_TOAST_ALERT",
            "CHAT_MSG_BN_INLINE_TOAST_BROADCAST CHAT_MSG_BN_INLINE_TOAST_BROADCAST_INFORM",
            "CHAT_MSG_BN_INLINE_TOAST_CONVERSATION CHAT_MSG_BN_WHISPER CHAT_MSG_BN_WHISPER_INFORM",
            "CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE CHAT_MSG_CHANNEL CHAT_MSG_CHANNEL_JOIN CHAT_MSG_CHANNEL_LEAVE",
            "CHAT_MSG_CHANNEL_LEAVE_PREVENTED CHAT_MSG_CHANNEL_LIST CHAT_MSG_CHANNEL_NOTICE",
            "CHAT_MSG_CHANNEL_NOTICE_USER CHAT_MSG_COLLECTED_APPEARANCE CHAT_MSG_COMBAT_FACTION_CHANGE",
            "CHAT_MSG_COMBAT_HONOR_GAIN CHAT_MSG_COMBAT_MISC_INFO CHAT_MSG_COMBAT_XP_GAIN",
            "CHAT_MSG_COMMUNITIES_CHANNEL CHAT_MSG_CURRENCY CHAT_MSG_DND CHAT_MSG_EMOTE CHAT_MSG_FILTERED",
            "CHAT_MSG_GUILD CHAT_MSG_GUILD_ACHIEVEMENT CHAT_MSG_GUILD_DISCORD CHAT_MSG_GUILD_ITEM_LOOTED",
            "CHAT_MSG_IGNORED CHAT_MSG_INSTANCE_CHAT CHAT_MSG_INSTANCE_CHAT_LEADER CHAT_MSG_LOOT CHAT_MSG_MONEY",
            "CHAT_MSG_MONSTER_EMOTE CHAT_MSG_MONSTER_PARTY CHAT_MSG_MONSTER_SAY CHAT_MSG_MONSTER_WHISPER",
            "CHAT_MSG_MONSTER_YELL CHAT_MSG_OFFICER CHAT_MSG_OPENING CHAT_MSG_PARTY CHAT_MSG_PARTY_LEADER",
            "CHAT_MSG_PET_BATTLE_COMBAT_LOG CHAT_MSG_PET_BATTLE_INFO CHAT_MSG_PET_INFO CHAT_MSG_PING",
            "CHAT_MSG_RAID CHAT_MSG_RAID_BOSS_EMOTE CHAT_MSG_RAID_BOSS_WHISPER CHAT_MSG_RAID_LEADER",
            "CHAT_MSG_RAID_WARNING CHAT_MSG_RESTRICTED CHAT_MSG_SAY CHAT_MSG_SKILL CHAT_MSG_SYSTEM",
            "CHAT_MSG_TARGETICONS CHAT_MSG_TEXT_EMOTE CHAT_MSG_TRADESKILLS CHAT_MSG_VOICE_TEXT CHAT_MSG_WHISPER",
            "CHAT_MSG_WHISPER_INFORM CHAT_MSG_YELL CHAT_REGIONAL_SEND_FAILED CHAT_REGIONAL_STATUS_CHANGED",
            "CHAT_SERVER_DISCONNECTED CHAT_SERVER_RECONNECTED CHEST_REWARDS_UPDATED_FROM_SERVER CINEMATIC_START",
            "CINEMATIC_STOP CLASS_TALENTS_SWITCH_TO_LOADOUT_BY_INDEX CLASS_TALENTS_SWITCH_TO_LOADOUT_BY_NAME",
            "CLASS_TALENTS_SWITCH_TO_SPECIALIZATION_BY_INDEX CLASS_TALENTS_SWITCH_TO_SPECIALIZATION_BY_NAME",
            "CLASS_TRIAL_TIMER_START CLASS_TRIAL_UPGRADE_COMPLETE CLEAR_BOSS_EMOTES",
            "CLICKBINDINGS_SET_HIGHLIGHTS_SHOWN CLIENT_SCENE_CLOSED CLIENT_SCENE_OPENED",
            "CLOSE_CHARTER_CONFIRMATION_UI CLOSE_CREATE_CHARTER_NEIGHBORHOOD_UI",
            "CLOSE_CREATE_GUILD_NEIGHBORHOOD_UI CLOSE_INBOX_ITEM CLOSE_PLOT_CORNERSTONE CLOSE_TABARD_FRAME",
            "CLUB_ADDED CLUB_ERROR CLUB_FINDER_APPLICANT_INVITE_RECIEVED CLUB_FINDER_APPLICATIONS_UPDATED",
            "CLUB_FINDER_CAN_WHISPER_APPLICANT CLUB_FINDER_CLUB_LIST_RETURNED CLUB_FINDER_CLUB_REPORTED",
            "CLUB_FINDER_COMMUNITY_OFFLINE_JOIN CLUB_FINDER_ENABLED_OR_DISABLED",
            "CLUB_FINDER_GUILD_REALM_NAME_UPDATED CLUB_FINDER_LINKED_CLUB_RETURNED",
            "CLUB_FINDER_MEMBERSHIP_LIST_CHANGED CLUB_FINDER_PLAYER_PENDING_LIST_RECIEVED",
            "CLUB_FINDER_POST_UPDATED CLUB_FINDER_RECRUITMENT_POST_RETURNED CLUB_FINDER_RECRUITS_UPDATED",
            "CLUB_FINDER_RECRUIT_LIST_CHANGED CLUB_INVITATIONS_RECEIVED_FOR_CLUB CLUB_INVITATION_ADDED_FOR_SELF",
            "CLUB_INVITATION_REMOVED_FOR_SELF CLUB_MEMBERS_UPDATED CLUB_MEMBER_ADDED CLUB_MEMBER_PRESENCE_UPDATED",
            "CLUB_MEMBER_REMOVED CLUB_MEMBER_ROLE_UPDATED CLUB_MEMBER_UPDATED CLUB_MESSAGE_ADDED",
            "CLUB_MESSAGE_HISTORY_RECEIVED CLUB_MESSAGE_UPDATED CLUB_REMOVED CLUB_REMOVED_MESSAGE",
            "CLUB_SELF_MEMBER_ROLE_UPDATED CLUB_STREAMS_LOADED CLUB_STREAM_ADDED CLUB_STREAM_REMOVED",
            "CLUB_STREAM_SUBSCRIBED CLUB_STREAM_UNSUBSCRIBED CLUB_STREAM_UPDATED CLUB_TICKETS_RECEIVED",
            "CLUB_TICKET_CREATED CLUB_TICKET_RECEIVED CLUB_UPDATED COLOR_OVERRIDES_RESET COLOR_OVERRIDE_UPDATED",
            "COMBAT_LOG_APPLY_FILTER_SETTINGS COMBAT_LOG_ENTRIES_CLEARED COMBAT_LOG_EVENT",
            "COMBAT_LOG_EVENT_INTERNAL_UNFILTERED COMBAT_LOG_EVENT_UNFILTERED COMBAT_LOG_MESSAGE",
            "COMBAT_LOG_MESSAGE_LIMIT_CHANGED COMBAT_LOG_REFILTER_ENTRIES COMBAT_RATING_UPDATE COMBAT_TEXT_UPDATE",
            "COMBO_TARGET_CHANGED COMMENTATOR_COMBAT_EVENT COMMENTATOR_ENTER_WORLD COMMENTATOR_HISTORY_FLUSHED",
            "COMMENTATOR_IMMEDIATE_FOV_UPDATE COMMENTATOR_MAP_UPDATE COMMENTATOR_PLAYER_NAME_OVERRIDE_UPDATE",
            "COMMENTATOR_PLAYER_UPDATE COMMENTATOR_RESET_SETTINGS COMMENTATOR_TEAMS_SWAPPED",
            "COMMENTATOR_TEAM_NAME_UPDATE COMMODITY_PRICE_UNAVAILABLE COMMODITY_PRICE_UPDATED COMMODITY_PURCHASED",
            "COMMODITY_PURCHASE_FAILED COMMODITY_PURCHASE_SUCCEEDED COMMODITY_SEARCH_RESULTS_ADDED",
            "COMMODITY_SEARCH_RESULTS_RECEIVED COMMODITY_SEARCH_RESULTS_UPDATED",
            "COMPACT_UNIT_FRAME_PROFILES_LOADED COMPANION_LEARNED COMPANION_UNLEARNED COMPANION_UPDATE",
            "CONFIG_COMMIT_FAILED CONFIRM_BATTLE_NET_FRIEND_INVITE_SHOW CONFIRM_BEFORE_USE CONFIRM_BINDER",
            "CONFIRM_DISENCHANT_ROLL CONFIRM_LOOT_ROLL CONFIRM_PET_UNLEARN CONFIRM_SUMMON CONFIRM_TALENT_WIPE",
            "CONFIRM_XP_LOSS CONSOLE_CLEAR CONSOLE_COLORS_CHANGED CONSOLE_FONT_SIZE_CHANGED CONSOLE_LOG",
            "CONSOLE_MESSAGE CONTENT_TRACKING_IS_ENABLED_UPDATE CONTENT_TRACKING_LIST_UPDATE",
            "CONTENT_TRACKING_UPDATE CONTRIBUTION_CHANGED CONTRIBUTION_COLLECTOR_PENDING",
            "CONTRIBUTION_COLLECTOR_UPDATE CONTRIBUTION_COLLECTOR_UPDATE_SINGLE",
            "CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM CONVERT_TO_RAID_CONFIRMATION COOLDOWN_VIEWER_DATA_LOADED",
            "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED COOLDOWN_VIEWER_TABLE_HOTFIXED CORPSE_IN_INSTANCE",
            "CORPSE_IN_RANGE CORPSE_OUT_OF_RANGE COVENANT_CALLINGS_UPDATED COVENANT_CHOSEN COVENANT_PREVIEW_CLOSE",
            "COVENANT_PREVIEW_OPEN COVENANT_RENOWN_CATCH_UP_STATE_UPDATE COVENANT_SANCTUM_RENOWN_LEVEL_CHANGED",
            "CRAFTINGORDERS_CAN_REQUEST CRAFTINGORDERS_CLAIMED_ORDER_ADDED CRAFTINGORDERS_CLAIMED_ORDER_REMOVED",
            "CRAFTINGORDERS_CLAIMED_ORDER_UPDATED CRAFTINGORDERS_CLAIM_ORDER_RESPONSE",
            "CRAFTINGORDERS_CRAFT_ORDER_RESPONSE CRAFTINGORDERS_CUSTOMER_FAVORITES_CHANGED",
            "CRAFTINGORDERS_CUSTOMER_OPTIONS_PARSED CRAFTINGORDERS_DISPLAY_CRAFTER_FULFILLED_MSG",
            "CRAFTINGORDERS_FULFILL_ORDER_RESPONSE CRAFTINGORDERS_HIDE_CRAFTER CRAFTINGORDERS_HIDE_CUSTOMER",
            "CRAFTINGORDERS_ORDER_CANCEL_RESPONSE CRAFTINGORDERS_ORDER_PLACEMENT_RESPONSE",
            "CRAFTINGORDERS_REJECT_ORDER_RESPONSE CRAFTINGORDERS_RELEASE_ORDER_RESPONSE",
            "CRAFTINGORDERS_SHOW_CRAFTER CRAFTINGORDERS_SHOW_CUSTOMER CRAFTINGORDERS_UNEXPECTED_ERROR",
            "CRAFTINGORDERS_UPDATE_CUSTOMER_NAME CRAFTINGORDERS_UPDATE_ORDER_COUNT",
            "CRAFTINGORDERS_UPDATE_PERSONAL_ORDER_COUNTS CRAFTINGORDERS_UPDATE_REWARDS CRAFTING_DETAILS_UPDATE",
            "CRAFTING_HOUSE_DISABLED CREATE_NEIGHBORHOOD_RESULT CRITERIA_COMPLETE CRITERIA_EARNED CRITERIA_UPDATE",
            "CURRENCY_DISPLAY_UPDATE CURRENCY_TRANSFER_FAILED CURRENCY_TRANSFER_INITIATED",
            "CURRENCY_TRANSFER_LOG_UPDATE CURRENCY_TRANSFER_SUCCESS CURRENT_HOUSE_INFO_RECIEVED",
            "CURRENT_HOUSE_INFO_UPDATED CURRENT_SPELL_CAST_CHANGED CURSOR_CHANGED CVAR_UPDATE",
            "DAILY_RESET_INSTANCE_WELCOME DAMAGE_METER_COMBAT_SESSION_UPDATED",
            "DAMAGE_METER_CURRENT_SESSION_UPDATED DAMAGE_METER_RESET DECLINE_NEIGHBORHOOD_INVITATION_RESPONSE",
            "DELETE_ITEM_CONFIRM DELVES_ACCOUNT_DATA_ELEMENT_CHANGED DELVE_ASSIST_ACTION DIEL_CYCLE_CHANGED",
            "DISABLE_DECLINE_GUILD_INVITE DISABLE_LOW_LEVEL_RAID DISABLE_TAXI_BENCHMARK DISABLE_XP_GAIN",
            "DISCORD_GUILD_ACHIEVEMENT DISCORD_GUILD_LOBBY_UPDATE DISCORD_GUILD_SETTINGS_UPDATE",
            "DISCORD_LINK_UPDATE DISCORD_SERVER_LIST_UPDATE DISCORD_STATUS_UPDATE DISPLAY_EVENT_TOASTS",
            "DISPLAY_EVENT_TOAST_LINK DISPLAY_SIZE_CHANGED DUEL_FINISHED DUEL_INBOUNDS DUEL_OUTOFBOUNDS",
            "DUEL_REQUESTED DUEL_TO_THE_DEATH_REQUESTED DYE_COLOR_CATEGORY_UPDATED DYE_COLOR_UPDATED",
            "DYNAMIC_GOSSIP_POI_UPDATED ECLIPSE_DIRECTION_CHANGE EDIT_MODE_LAYOUTS_UPDATED EJ_DIFFICULTY_UPDATE",
            "EJ_LOOT_DATA_RECIEVED ENABLE_DECLINE_GUILD_INVITE ENABLE_LOW_LEVEL_RAID ENABLE_TAXI_BENCHMARK",
            "ENABLE_XP_GAIN ENCHANT_SPELL_COMPLETED ENCHANT_SPELL_SELECTED ENCOUNTER_END ENCOUNTER_LOOT_RECEIVED",
            "ENCOUNTER_START ENCOUNTER_STATE_CHANGED ENCOUNTER_TIMELINE_EVENT_ADDED",
            "ENCOUNTER_TIMELINE_EVENT_BLOCK_STATE_CHANGED ENCOUNTER_TIMELINE_EVENT_COLOR_CHANGED",
            "ENCOUNTER_TIMELINE_EVENT_HIGHLIGHT ENCOUNTER_TIMELINE_EVENT_REMOVED",
            "ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED ENCOUNTER_TIMELINE_EVENT_TRACK_CHANGED",
            "ENCOUNTER_TIMELINE_LAYOUT_UPDATED ENCOUNTER_TIMELINE_STATE_UPDATED ENCOUNTER_TIMELINE_VIEW_ACTIVATED",
            "ENCOUNTER_TIMELINE_VIEW_DEACTIVATED ENCOUNTER_WARNING END_BOUND_TRADEABLE",
            "ENTERED_DIFFERENT_INSTANCE_FROM_PARTY ENTITLEMENT_DELIVERED EQUIPMENT_SETS_CHANGED",
            "EQUIPMENT_SWAP_FINISHED EQUIPMENT_SWAP_PENDING EQUIP_BIND_CONFIRM EQUIP_BIND_REFUNDABLE_CONFIRM",
            "EQUIP_BIND_TRADEABLE_CONFIRM EVENT_REALM_QUEUES_UPDATED EVENT_SCHEDULER_UPDATE",
            "EXPAND_BAG_BAR_CHANGED EXTERNAL_EVENT_LAUNCH_URL_RESULT EXTERNAL_EVENT_URL_CHANGED",
            "EXTRA_BROWSE_INFO_RECEIVED FACTION_STANDING_CHANGED FIRST_FRAME_RENDERED FOG_OF_WAR_UPDATED",
            "FORBIDDEN_NAME_PLATE_CREATED FORBIDDEN_NAME_PLATE_UNIT_ADDED FORBIDDEN_NAME_PLATE_UNIT_REMOVED",
            "FORCE_REFRESH_HOUSE_FINDER FRAME_MANAGER_UPDATE_ALL FRAME_MANAGER_UPDATE_FRAME FRIENDLIST_UPDATE",
            "FULLSCREEN_BROWSER_SPINNER_HIDE FULLSCREEN_BROWSER_SPINNER_SHOW GAMEPAD_POSSESS_BAR_OVERRIDE_CHANGED",
            "GAMEPAD_STANCE_BAR_OVERRIDE_CHANGED GAME_MODE_DISPLAY_INFO_UPDATED",
            "GAME_MODE_DISPLAY_MODE_TOGGLE_DISABLED GAME_PAD_ACTIVE_CHANGED",
            "GAME_PAD_ALLOW_HOVER_EVENTS_WITH_FREE_LOOK_CHANGED GAME_PAD_CONFIGS_CHANGED GAME_PAD_CONNECTED",
            "GAME_PAD_DISCONNECTED GAME_PAD_POWER_CHANGED GAME_RULES_CHANGED GARRISON_ARCHITECT_CLOSED",
            "GARRISON_ARCHITECT_OPENED GARRISON_BUILDING_ACTIVATABLE GARRISON_BUILDING_ACTIVATED",
            "GARRISON_BUILDING_ERROR GARRISON_BUILDING_LIST_UPDATE GARRISON_BUILDING_PLACED",
            "GARRISON_BUILDING_REMOVED GARRISON_BUILDING_UPDATE GARRISON_FOLLOWER_ADDED",
            "GARRISON_FOLLOWER_CATEGORIES_UPDATED GARRISON_FOLLOWER_DURABILITY_CHANGED GARRISON_FOLLOWER_HEALED",
            "GARRISON_FOLLOWER_LIST_UPDATE GARRISON_FOLLOWER_REMOVED GARRISON_FOLLOWER_UPGRADED",
            "GARRISON_FOLLOWER_XP_CHANGED GARRISON_HIDE_LANDING_PAGE GARRISON_INVASION_AVAILABLE",
            "GARRISON_INVASION_UNAVAILABLE GARRISON_LANDINGPAGE_SHIPMENTS GARRISON_MISSION_AREA_BONUS_ADDED",
            "GARRISON_MISSION_BONUS_ROLL_COMPLETE GARRISON_MISSION_BONUS_ROLL_LOOT",
            "GARRISON_MISSION_COMPLETE_RESPONSE GARRISON_MISSION_FINISHED GARRISON_MISSION_LIST_UPDATE",
            "GARRISON_MISSION_NPC_CLOSED GARRISON_MISSION_NPC_OPENED GARRISON_MISSION_REWARD_INFO",
            "GARRISON_MISSION_STARTED GARRISON_MONUMENT_CLOSE_UI GARRISON_MONUMENT_LIST_LOADED",
            "GARRISON_MONUMENT_REPLACED GARRISON_MONUMENT_SELECTED_TROPHY_ID_LOADED GARRISON_MONUMENT_SHOW_UI",
            "GARRISON_RANDOM_MISSION_ADDED GARRISON_RECALL_PORTAL_LAST_USED_TIME GARRISON_RECALL_PORTAL_USED",
            "GARRISON_RECRUITMENT_FOLLOWERS_GENERATED GARRISON_RECRUITMENT_NPC_CLOSED",
            "GARRISON_RECRUITMENT_NPC_OPENED GARRISON_RECRUITMENT_READY GARRISON_RECRUIT_FOLLOWER_RESULT",
            "GARRISON_SHIPMENT_RECEIVED GARRISON_SHIPYARD_NPC_CLOSED GARRISON_SHIPYARD_NPC_OPENED",
            "GARRISON_SHOW_LANDING_PAGE GARRISON_SPEC_GROUPS_CLEARED GARRISON_SPEC_GROUP_UPDATED",
            "GARRISON_TALENT_COMPLETE GARRISON_TALENT_EVENT_UPDATE GARRISON_TALENT_NPC_CLOSED",
            "GARRISON_TALENT_NPC_OPENED GARRISON_TALENT_RESEARCH_STARTED GARRISON_TALENT_UNLOCKS_RESULT",
            "GARRISON_TALENT_UPDATE GARRISON_TRADESKILL_NPC_CLOSED GARRISON_UPDATE GARRISON_UPGRADEABLE_RESULT",
            "GARRISON_USE_PARTY_GARRISON_CHANGED GDF_SIM_COMPLETE GENERIC_ERROR GENERIC_WIDGET_DISPLAY_SHOW",
            "GET_ITEM_INFO_RECEIVED GLOBAL_MOUSE_DOWN GLOBAL_MOUSE_UP GLOBAL_REGION_MOUSE_DOWN",
            "GLOBAL_REGION_MOUSE_UP GLUE_SCREENSHOT_FAILED GLUE_SCREENSHOT_STARTED GLUE_SCREENSHOT_SUCCEEDED",
            "GM_PLAYER_INFO GOSSIP_CLOSED GOSSIP_CONFIRM GOSSIP_CONFIRM_CANCEL GOSSIP_ENTER_CODE",
            "GOSSIP_OPTIONS_REFRESHED GOSSIP_SHOW GROUP_BUFF_VISUAL_ALERTS_CHANGED GROUP_FORMED",
            "GROUP_INVITE_CONFIRMATION GROUP_JOINED GROUP_LEFT GROUP_ROSTER_UPDATE GUILDBANKBAGSLOTS_CHANGED",
            "GUILDBANKFRAME_CLOSED GUILDBANKFRAME_OPENED GUILDBANKLOG_UPDATE GUILDBANK_ITEM_LOCK_CHANGED",
            "GUILDBANK_TEXT_CHANGED GUILDBANK_UPDATE_MONEY GUILDBANK_UPDATE_TABS GUILDBANK_UPDATE_TEXT",
            "GUILDBANK_UPDATE_WITHDRAWMONEY GUILDTABARD_UPDATE GUILD_CHALLENGE_COMPLETED GUILD_CHALLENGE_UPDATED",
            "GUILD_EVENT_LOG_UPDATE GUILD_INVITE_CANCEL GUILD_INVITE_REQUEST GUILD_MOTD GUILD_NEWS_UPDATE",
            "GUILD_PARTY_STATE_UPDATED GUILD_PREFERRED_PLAY_SETTINGS_UPDATED GUILD_RANKS_UPDATE",
            "GUILD_RANKS_UPDATE_ACTIVE_PLAYER GUILD_RECIPE_KNOWN_BY_MEMBERS GUILD_REGISTRAR_CLOSED",
            "GUILD_REGISTRAR_SHOW GUILD_RENAME_NAME_CHECK GUILD_RENAME_REFUND_RESULT GUILD_RENAME_REQUIRED",
            "GUILD_RENAME_STATUS_UPDATE GUILD_REWARDS_LIST GUILD_REWARDS_LIST_UPDATE GUILD_ROSTER_UPDATE",
            "GUILD_TRADESKILL_UPDATE GX_RESTARTED HANDLE_UI_ACTION HARDCORE_DEATHS HEARTHSTONE_BOUND",
            "HEIRLOOMS_UPDATED HEIRLOOM_UPGRADE_TARGETING_CHANGED HIDDEN_GROUP_BUFFS_CHANGED",
            "HIDE_HYPERLINK_TOOLTIP HIDE_SUBTITLE HONOR_LEVEL_UPDATE HONOR_XP_UPDATE HOUSE_DECOR_ADDED_TO_CHEST",
            "HOUSE_EDITOR_AVAILABILITY_CHANGED HOUSE_EDITOR_MODE_CHANGED HOUSE_EDITOR_MODE_CHANGE_FAILURE",
            "HOUSE_EXTERIOR_DECOR_HIDDEN_CHANGED HOUSE_EXTERIOR_POSITION_FAILURE HOUSE_EXTERIOR_POSITION_SUCCESS",
            "HOUSE_EXTERIOR_TYPE_UNLOCKED HOUSE_FINDER_NEIGHBORHOOD_DATA_RECIEVED HOUSE_INFO_UPDATED",
            "HOUSE_LEVEL_CHANGED HOUSE_LEVEL_FAVOR_UPDATED HOUSE_PLOT_ENTERED HOUSE_PLOT_EXITED",
            "HOUSE_RESERVATION_RESPONSE_RECIEVED HOUSE_RESET_COMPLETED HOUSE_RESET_FAILED",
            "HOUSING_BASIC_MODE_HOVERED_TARGET_CHANGED HOUSING_BASIC_MODE_PLACEMENT_FLAGS_UPDATED",
            "HOUSING_BASIC_MODE_SELECTED_TARGET_CHANGED HOUSING_BLUEPRINTS_AVAILABILITY_CHANGED",
            "HOUSING_BLUEPRINT_COLLECTION_FAILURE HOUSING_BLUEPRINT_COLLECTION_RECEIVED",
            "HOUSING_BLUEPRINT_CONTENTS_FAILURE HOUSING_BLUEPRINT_CONTENTS_RECEIVED",
            "HOUSING_BLUEPRINT_DELETE_FAILURE HOUSING_BLUEPRINT_DELETE_SUCCESS HOUSING_BLUEPRINT_EXPORT_FAILURE",
            "HOUSING_BLUEPRINT_EXPORT_SUCCESS HOUSING_BLUEPRINT_IMPORT_FAILURE HOUSING_BLUEPRINT_IMPORT_STARTED",
            "HOUSING_BLUEPRINT_IMPORT_SUCCESS HOUSING_BLUEPRINT_RENAME_FAILURE HOUSING_BLUEPRINT_RENAME_SUCCESS",
            "HOUSING_CATALOG_CATEGORY_UPDATED HOUSING_CATALOG_SUBCATEGORY_UPDATED",
            "HOUSING_CLEANUP_MODE_HOVERED_TARGET_CHANGED HOUSING_CLEANUP_MODE_TARGET_SELECTED",
            "HOUSING_CORE_FIXTURE_CHANGED HOUSING_CUSTOMIZE_MODE_HOVERED_TARGET_CHANGED",
            "HOUSING_CUSTOMIZE_MODE_SELECTED_TARGET_CHANGED HOUSING_DECOR_ADD_TO_PREVIEW_LIST",
            "HOUSING_DECOR_CUSTOMIZATION_CHANGED HOUSING_DECOR_DYE_FAILURE",
            "HOUSING_DECOR_FREE_PLACE_STATUS_CHANGED HOUSING_DECOR_GRID_SNAP_OCCURRED",
            "HOUSING_DECOR_GRID_SNAP_STATUS_CHANGED HOUSING_DECOR_GRID_VISIBILITY_STATUS_CHANGED",
            "HOUSING_DECOR_PLACE_FAILURE HOUSING_DECOR_PLACE_SUCCESS HOUSING_DECOR_PRECISION_MANIPULATION_EVENT",
            "HOUSING_DECOR_PRECISION_MANIPULATION_STATUS_CHANGED HOUSING_DECOR_PRECISION_SUBMODE_CHANGED",
            "HOUSING_DECOR_PREVIEW_LIST_REMOVE_FROM_WORLD HOUSING_DECOR_PREVIEW_LIST_UPDATED",
            "HOUSING_DECOR_PREVIEW_STATE_CHANGED HOUSING_DECOR_REMOVED HOUSING_DECOR_SELECT_RESPONSE",
            "HOUSING_EXPERT_MODE_HOVERED_TARGET_CHANGED HOUSING_EXPERT_MODE_PLACEMENT_FLAGS_UPDATED",
            "HOUSING_EXPERT_MODE_SELECTED_TARGET_CHANGED HOUSING_FIXTURE_HOVER_CHANGED",
            "HOUSING_FIXTURE_POINT_FRAMES_RELEASED HOUSING_FIXTURE_POINT_FRAME_ADDED",
            "HOUSING_FIXTURE_POINT_FRAME_RELEASED HOUSING_FIXTURE_POINT_SELECTION_CHANGED",
            "HOUSING_FIXTURE_UNLOCKED HOUSING_INSPECT_MODE_DECOR_HOVERED_CHANGED",
            "HOUSING_INSPECT_MODE_STATE_UPDATED HOUSING_LAYOUT_DOOR_SELECTED",
            "HOUSING_LAYOUT_DOOR_SELECTION_CHANGED HOUSING_LAYOUT_DRAG_TARGET_CHANGED",
            "HOUSING_LAYOUT_FLOORPLAN_SELECTION_CHANGED HOUSING_LAYOUT_OCCUPIED_FLOOR_RANGE_CHANGED",
            "HOUSING_LAYOUT_PIN_FRAMES_RELEASED HOUSING_LAYOUT_PIN_FRAME_ADDED HOUSING_LAYOUT_PIN_FRAME_RELEASED",
            "HOUSING_LAYOUT_ROOM_COMPONENT_THEME_SET_CHANGED HOUSING_LAYOUT_ROOM_MOVED",
            "HOUSING_LAYOUT_ROOM_MOVE_INVALID HOUSING_LAYOUT_ROOM_RECEIVED HOUSING_LAYOUT_ROOM_REMOVED",
            "HOUSING_LAYOUT_ROOM_RETURNED HOUSING_LAYOUT_ROOM_SELECTION_CHANGED HOUSING_LAYOUT_ROOM_SNAPPED",
            "HOUSING_LAYOUT_VIEWED_FLOOR_CHANGED HOUSING_MARKET_AVAILABILITY_UPDATED",
            "HOUSING_NEW_DECOR_PLACE_COMPLETE HOUSING_NUM_DECOR_PLACED_CHANGED HOUSING_REFUND_LIST_UPDATED",
            "HOUSING_ROOM_COMPONENT_CUSTOMIZATION_CHANGED HOUSING_ROOM_COMPONENT_CUSTOMIZATION_CHANGE_FAILED",
            "HOUSING_SERVICES_AVAILABILITY_UPDATED HOUSING_SET_EXTERIOR_HOUSE_SIZE_RESPONSE",
            "HOUSING_SET_EXTERIOR_HOUSE_TYPE_RESPONSE HOUSING_SET_FIXTURE_RESPONSE HOUSING_STORAGE_ENTRY_UPDATED",
            "HOUSING_STORAGE_UPDATED IGNORELIST_UPDATE IGNORE_NEIGHBORHOOD_RESPONSE IMMERSIVE_INTERACTION_BEGIN",
            "IMMERSIVE_INTERACTION_END INCOMING_RESURRECT_CHANGED INCOMING_SUMMON_CHANGED INITIAL_CLUBS_LOADED",
            "INITIAL_HOTFIXES_APPLIED INITIATIVE_ACTIVITY_LOG_UPDATED INITIATIVE_COMPLETED",
            "INITIATIVE_TASKS_TRACKED_LIST_CHANGED INITIATIVE_TASKS_TRACKED_UPDATED INITIATIVE_TASK_COMPLETED",
            "INPUT_DEVICE_INTERFACE_TRANSITION INSPECT_ACHIEVEMENT_READY INSPECT_HONOR_UPDATE INSPECT_READY",
            "INSTANCE_ABANDON_VOTE_FINISHED INSTANCE_ABANDON_VOTE_STARTED INSTANCE_ABANDON_VOTE_UPDATED",
            "INSTANCE_BOOT_START INSTANCE_BOOT_STOP INSTANCE_ENCOUNTER_ADD_TIMER INSTANCE_ENCOUNTER_ENGAGE_UNIT",
            "INSTANCE_ENCOUNTER_OBJECTIVE_COMPLETE INSTANCE_ENCOUNTER_OBJECTIVE_START",
            "INSTANCE_ENCOUNTER_OBJECTIVE_UPDATE INSTANCE_GROUP_SIZE_CHANGED INSTANCE_LEAVER_STATUS_CHANGED",
            "INSTANCE_LOCK_START INSTANCE_LOCK_STOP INSTANCE_LOCK_WARNING INSTANCE_RESET_WARNING",
            "INVENTORY_SEARCH_UPDATE INVITE_TO_PARTY_CONFIRMATION INVITE_TRAVEL_PASS_CONFIRMATION",
            "ISLANDS_QUEUE_CLOSE ISLANDS_QUEUE_OPEN ISLAND_AZERITE_GAIN ISLAND_COMPLETED ITEM_CHANGED",
            "ITEM_CONVERSION_DATA_READY ITEM_COUNT_CHANGED ITEM_DATA_LOAD_RESULT",
            "ITEM_INTERACTION_CHARGE_INFO_UPDATED ITEM_INTERACTION_ITEM_SELECTION_UPDATED",
            "ITEM_KEY_ITEM_INFO_RECEIVED ITEM_LOCKED ITEM_LOCK_CHANGED ITEM_PURCHASED ITEM_PUSH",
            "ITEM_RESTORATION_BUTTON_STATUS ITEM_SEARCH_RESULTS_ADDED ITEM_SEARCH_RESULTS_UPDATED ITEM_TEXT_BEGIN",
            "ITEM_TEXT_CLOSED ITEM_TEXT_READY ITEM_TEXT_TRANSLATION ITEM_UNLOCKED ITEM_UPGRADE_FAILED",
            "ITEM_UPGRADE_MASTER_SET_ITEM ITEM_UPGRADE_MASTER_UPDATE JAILERS_TOWER_LEVEL_UPDATE",
            "KNOWN_TITLES_UPDATE LANGUAGE_LIST_CHANGED LEARNED_SPELL_IN_SKILL_LINE LEAVE_PARTY_CONFIRMATION",
            "LEAVING_TUTORIAL_AREA LEGACY_FRIEND_SYSTEM_STATUS_UPDATED LEGACY_LOOT_RULES_CHANGED",
            "LET_RECENT_ALLIES_SEE_LOCATION_SETTING_UPDATED LFG_BOOT_PROPOSAL_UPDATE LFG_COMPLETION_REWARD",
            "LFG_COOLDOWNS_UPDATED LFG_ENABLED_STATE_CHANGED LFG_GROUP_DELISTED_LEADERSHIP_CHANGE",
            "LFG_INVALID_ERROR_MESSAGE LFG_LIST_ACTIVE_ENTRY_UPDATE LFG_LIST_APPLICANT_LIST_UPDATED",
            "LFG_LIST_APPLICANT_UPDATED LFG_LIST_APPLICATION_STATUS_UPDATED LFG_LIST_AVAILABILITY_UPDATE",
            "LFG_LIST_CENSORED_ACTIVE_ENTRY_UPDATE LFG_LIST_ENTRY_CREATION_FAILED LFG_LIST_ENTRY_EXPIRED_TIMEOUT",
            "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS LFG_LIST_JOINED_GROUP",
            "LFG_LIST_REVEALED_CENSORED_ACTIVE_ENTRY LFG_LIST_ROLE_UPDATE LFG_LIST_SEARCH_FAILED",
            "LFG_LIST_SEARCH_RESULTS_RECEIVED LFG_LIST_SEARCH_RESULT_UPDATED LFG_LIST_SHOW_SEARCH",
            "LFG_LIST_UPDATE_SEARCH_RESULTS LFG_LOCK_INFO_RECEIVED LFG_OFFER_CONTINUE LFG_OPEN_FROM_GOSSIP",
            "LFG_PROPOSAL_DONE LFG_PROPOSAL_FAILED LFG_PROPOSAL_SHOW LFG_PROPOSAL_SUCCEEDED LFG_PROPOSAL_UPDATE",
            "LFG_QUEUE_STATUS_UPDATE LFG_READY_CHECK_DECLINED LFG_READY_CHECK_HIDE",
            "LFG_READY_CHECK_PLAYER_IS_READY LFG_READY_CHECK_SHOW LFG_READY_CHECK_UPDATE LFG_ROLE_CHECK_DECLINED",
            "LFG_ROLE_CHECK_HIDE LFG_ROLE_CHECK_ROLE_CHOSEN LFG_ROLE_CHECK_SHOW LFG_ROLE_CHECK_UPDATE",
            "LFG_ROLE_UPDATE LFG_UPDATE LFG_UPDATE_RANDOM_INFO LIFESTEAL_UPDATE LOADING_SCREEN_DISABLED",
            "LOADING_SCREEN_ENABLED LOBBY_MATCHMAKER_QUEUE_ABANDONED LOBBY_MATCHMAKER_QUEUE_ERROR",
            "LOBBY_MATCHMAKER_QUEUE_EXPIRED LOBBY_MATCHMAKER_QUEUE_POPPED LOBBY_MATCHMAKER_QUEUE_STATUS_UPDATE",
            "LOCALPLAYER_PET_RENAMED LOC_RESULT LOGOUT_CANCEL LOOT_BIND_CONFIRM LOOT_CLOSED",
            "LOOT_HISTORY_CLEAR_HISTORY LOOT_HISTORY_GO_TO_ENCOUNTER LOOT_HISTORY_ONE_HUNDRED_ROLL",
            "LOOT_HISTORY_UPDATE_DROP LOOT_HISTORY_UPDATE_ENCOUNTER LOOT_ITEM_AVAILABLE LOOT_ITEM_ROLL_WON",
            "LOOT_JOURNAL_ITEM_UPDATE LOOT_OPENED LOOT_READY LOOT_ROLLS_COMPLETE LOOT_SLOT_CHANGED",
            "LOOT_SLOT_CLEARED LORE_TEXT_UPDATED_CAMPAIGN LOSS_OF_CONTROL_ADDED LOSS_OF_CONTROL_COMMENTATOR_ADDED",
            "LOSS_OF_CONTROL_COMMENTATOR_UPDATE LOSS_OF_CONTROL_UPDATE LUA_WARNING MACRO_ACTION_BLOCKED",
            "MACRO_ACTION_FORBIDDEN MAIL_CLOSED MAIL_FAILED MAIL_INBOX_UPDATE MAIL_LOCK_SEND_ITEMS",
            "MAIL_OPEN_ALL_CANCELED MAIL_SEND_INFO_UPDATE MAIL_SEND_SUCCESS MAIL_SHOW MAIL_SUCCESS",
            "MAIL_UNLOCK_SEND_ITEMS MAIN_SPEC_NEED_ROLL MAJOR_FACTION_INTERACTION_ENDED",
            "MAJOR_FACTION_INTERACTION_STARTED MAJOR_FACTION_RENOWN_LEVEL_CHANGED MAJOR_FACTION_UNLOCKED",
            "MAP_EXPLORATION_UPDATED MASTERY_UPDATE MAX_EXPANSION_LEVEL_UPDATED",
            "MAX_SPELL_START_RECOVERY_OFFSET_CHANGED MENTORSHIP_STATUS_CHANGED MERCHANT_CLOSED",
            "MERCHANT_CONFIRM_TRADE_TIMER_REMOVAL MERCHANT_FILTER_ITEM_UPDATE MERCHANT_SHOW MERCHANT_UPDATE",
            "MINIMAP_PING MINIMAP_UPDATE_TRACKING MINIMAP_UPDATE_ZOOM MIN_EXPANSION_LEVEL_UPDATED",
            "MIRROR_TIMER_PAUSE MIRROR_TIMER_START MIRROR_TIMER_STOP MODIFIER_STATE_CHANGED MOUNT_CURSOR_CLEAR",
            "MOUNT_EQUIPMENT_APPLY_RESULT MOUNT_JOURNAL_SEARCH_UPDATED MOUNT_JOURNAL_USABILITY_CHANGED",
            "MOVE_OUT_RESERVATION_UPDATED MUTELIST_UPDATE MYTHIC_PLUS_CURRENT_AFFIX_UPDATE",
            "MYTHIC_PLUS_NEW_WEEKLY_RECORD NAME_PLATE_CREATED NAME_PLATE_UNIT_ADDED",
            "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED NAME_PLATE_UNIT_REMOVED NAVIGATION_DESTINATION_REACHED",
            "NAVIGATION_FRAME_CREATED NAVIGATION_FRAME_DESTROYED NEIGHBORHOOD_GUILD_SIZE_VALIDATED",
            "NEIGHBORHOOD_INFO_UPDATED NEIGHBORHOOD_INITIATIVE_UPDATED NEIGHBORHOOD_INVITE_RESPONSE",
            "NEIGHBORHOOD_LIST_UPDATED NEIGHBORHOOD_MAP_DATA_UPDATED NEIGHBORHOOD_NAME_UPDATED",
            "NEIGHBORHOOD_NAME_VALIDATED NEUTRAL_FACTION_SELECT_RESULT NEWCOMER_GRADUATION",
            "NEW_HOUSING_ITEM_ACQUIRED NEW_MATCHMAKING_PARTY_INVITE NEW_MOUNT_ADDED NEW_PET_ADDED",
            "NEW_RECIPE_LEARNED NEW_RUNEFORGE_POWER_ADDED NEW_TOY_ADDED NEW_WARBAND_SCENE_ADDED NEW_WMO_CHUNK",
            "NOTCHED_DISPLAY_MODE_CHANGED NOTIFY_CHAT_SUPPRESSED NOTIFY_PVP_AFK_RESULT NOTIFY_TURN_STRAFE_CHANGE",
            "NPE_TUTORIAL_UPDATE OBJECT_ENTERED_AOI OBJECT_LEFT_AOI OBLITERUM_FORGE_PENDING_ITEM_CHANGED",
            "OPEN_CHARTER_CONFIRMATION_UI OPEN_CREATE_CHARTER_NEIGHBORHOOD_UI OPEN_CREATE_GUILD_NEIGHBORHOOD_UI",
            "OPEN_MASTER_LOOT_LIST OPEN_NEIGHBORHOOD_CHARTER OPEN_NEIGHBORHOOD_CHARTER_SIGNATURE_REQUEST",
            "OPEN_PLOT_CORNERSTONE OPEN_RECIPE_RESPONSE OPEN_SPLASH_SCREEN OPEN_TABARD_FRAME",
            "OWNED_AUCTIONS_UPDATED OWNED_AUCTION_BIDDER_INFO_RECEIVED PARTY_ELIGIBILITY_FOR_DELVE_TIERS_CHANGED",
            "PARTY_INVITE_CANCEL PARTY_INVITE_REQUEST PARTY_KILL PARTY_LEADER_CHANGED PARTY_LFG_RESTRICTED",
            "PARTY_LOOT_METHOD_CHANGED PARTY_MEMBER_DISABLE PARTY_MEMBER_ENABLE PENDING_AZERITE_ESSENCE_CHANGED",
            "PENDING_NEIGHBORHOOD_INVITES_RECIEVED PERKS_ACTIVITIES_TRACKED_LIST_CHANGED",
            "PERKS_ACTIVITIES_TRACKED_UPDATED PERKS_ACTIVITIES_UPDATED PERKS_ACTIVITY_COMPLETED",
            "PERKS_PROGRAM_ADD_PENDING_SHOP_ITEM PERKS_PROGRAM_CLOSE PERKS_PROGRAM_CURRENCY_AWARDED",
            "PERKS_PROGRAM_CURRENCY_REFRESH PERKS_PROGRAM_DATA_REFRESH PERKS_PROGRAM_DATA_SPECIFIC_ITEM_REFRESH",
            "PERKS_PROGRAM_DISABLED PERKS_PROGRAM_OPEN PERKS_PROGRAM_PURCHASE_CART_SUCCESS",
            "PERKS_PROGRAM_PURCHASE_SUCCESS PERKS_PROGRAM_REFUND_SUCCESS PERKS_PROGRAM_REMOVE_PENDING_SHOP_ITEM",
            "PERKS_PROGRAM_RESULT_ERROR PERKS_PROGRAM_SET_FROZEN_ITEM PETITION_CLOSED PETITION_SHOW",
            "PET_ATTACK_START PET_ATTACK_STOP PET_BAR_HIDEGRID PET_BAR_SHOWGRID PET_BAR_UPDATE",
            "PET_BAR_UPDATE_COOLDOWN PET_BAR_UPDATE_USABLE PET_BATTLE_ABILITY_CHANGED PET_BATTLE_ACTION_SELECTED",
            "PET_BATTLE_AURA_APPLIED PET_BATTLE_AURA_CANCELED PET_BATTLE_AURA_CHANGED PET_BATTLE_CAPTURED",
            "PET_BATTLE_CLOSE PET_BATTLE_FINAL_ROUND PET_BATTLE_HEALTH_CHANGED PET_BATTLE_LEVEL_CHANGED",
            "PET_BATTLE_LOOT_RECEIVED PET_BATTLE_MAX_HEALTH_CHANGED PET_BATTLE_OPENING_DONE",
            "PET_BATTLE_OPENING_START PET_BATTLE_OVER PET_BATTLE_OVERRIDE_ABILITY PET_BATTLE_PET_CHANGED",
            "PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE PET_BATTLE_PET_ROUND_RESULTS PET_BATTLE_PET_TYPE_CHANGED",
            "PET_BATTLE_PVP_DUEL_REQUESTED PET_BATTLE_PVP_DUEL_REQUEST_CANCEL PET_BATTLE_QUEUE_PROPOSAL_ACCEPTED",
            "PET_BATTLE_QUEUE_PROPOSAL_DECLINED PET_BATTLE_QUEUE_PROPOSE_MATCH PET_BATTLE_QUEUE_STATUS",
            "PET_BATTLE_XP_CHANGED PET_DISMISS_START PET_FORCE_NAME_DECLENSION PET_INFO_UPDATE",
            "PET_JOURNAL_AUTO_SLOTTED_PET PET_JOURNAL_CAGE_FAILED PET_JOURNAL_LIST_UPDATE",
            "PET_JOURNAL_NEW_BATTLE_SLOT PET_JOURNAL_PETS_HEALED PET_JOURNAL_PET_DELETED PET_JOURNAL_PET_RESTORED",
            "PET_JOURNAL_PET_REVOKED PET_JOURNAL_TRAP_LEVEL_SET PET_ORDER_MOVE_TO_PENDING_CHANGED",
            "PET_SPECIALIZATION_CHANGED PET_STABLE_CLOSED PET_STABLE_FAVORITES_UPDATED PET_STABLE_SHOW",
            "PET_STABLE_UPDATE PET_STATS_UPDATE PET_UI_CLOSE PET_UI_UPDATE PHOTO_SHARING_AUTHORIZATION_NEEDED",
            "PHOTO_SHARING_AUTHORIZATION_UPDATED PHOTO_SHARING_PHOTO_UPLOAD_STATUS PHOTO_SHARING_SCREENSHOT_READY",
            "PHOTO_SHARING_THIRD_PARTY_AUTHORIZATION_NEEDED PING_SYSTEM_ERROR PLAYERBANKSLOTS_CHANGED",
            "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED PLAYER_ALIVE PLAYER_AVG_ITEM_LEVEL_UPDATE PLAYER_CAMPING",
            "PLAYER_CAN_GLIDE_CHANGED PLAYER_CHARACTER_LIST_UPDATED PLAYER_CHOICE_CLOSE PLAYER_CHOICE_UPDATE",
            "PLAYER_CONTROL_GAINED PLAYER_CONTROL_LOST PLAYER_DAMAGE_DONE_MODS PLAYER_DEAD",
            "PLAYER_DIFFICULTY_CHANGED PLAYER_ENTERING_BATTLEGROUND PLAYER_ENTERING_WORLD PLAYER_ENTER_COMBAT",
            "PLAYER_EQUIPMENT_CHANGED PLAYER_FARSIGHT_FOCUS_CHANGED PLAYER_FLAGS_CHANGED PLAYER_FOCUS_CHANGED",
            "PLAYER_GAINS_VEHICLE_DATA PLAYER_GUILD_UPDATE PLAYER_HOUSE_LIST_UPDATED PLAYER_IMPULSE_APPLIED",
            "PLAYER_INSIDE_QUEST_BLOB_STATE_CHANGED PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
            "PLAYER_INTERACTION_MANAGER_FRAME_SHOW PLAYER_IN_COMBAT_CHANGED PLAYER_IS_GLIDING_CHANGED",
            "PLAYER_JOINED_PVP_MATCH PLAYER_LEARN_PVP_TALENT_FAILED PLAYER_LEARN_TALENT_FAILED",
            "PLAYER_LEAVE_COMBAT PLAYER_LEAVING_WORLD PLAYER_LEVEL_CHANGED PLAYER_LEVEL_UP PLAYER_LOGIN",
            "PLAYER_LOGOUT PLAYER_LOOT_SPEC_UPDATED PLAYER_LOSES_VEHICLE_DATA PLAYER_MAP_CHANGED",
            "PLAYER_MAX_LEVEL_UPDATE PLAYER_MONEY PLAYER_MOUNT_DISPLAY_CHANGED PLAYER_PVP_FLAG_CHANGED",
            "PLAYER_PVP_KILLS_CHANGED PLAYER_PVP_RANK_CHANGED PLAYER_PVP_TALENT_UPDATE PLAYER_QUITING",
            "PLAYER_REGEN_DISABLED PLAYER_REGEN_ENABLED PLAYER_REPORT_SUBMITTED PLAYER_ROLES_ASSIGNED",
            "PLAYER_SKINNED PLAYER_SOFT_ENEMY_CHANGED PLAYER_SOFT_FRIEND_CHANGED PLAYER_SOFT_INTERACT_CHANGED",
            "PLAYER_SOFT_TARGET_INTERACTION PLAYER_SPECIALIZATION_CHANGED PLAYER_STARTED_LOOKING",
            "PLAYER_STARTED_MOVING PLAYER_STARTED_TURNING PLAYER_STOPPED_LOOKING PLAYER_STOPPED_MOVING",
            "PLAYER_STOPPED_TURNING PLAYER_SWING PLAYER_SWING_RANGE_UPDATE PLAYER_TALENT_UPDATE",
            "PLAYER_TARGET_CHANGED PLAYER_TARGET_DIED PLAYER_TOTEM_UPDATE PLAYER_TRADE_CURRENCY",
            "PLAYER_TRADE_MONEY PLAYER_TRIAL_XP_UPDATE PLAYER_UNGHOST PLAYER_UPDATE_RESTING PLAYER_XP_UPDATE",
            "PLAY_MOVIE PORTRAITS_UPDATED POST_MATCH_CURRENCY_REWARD_UPDATE POST_MATCH_ITEM_REWARD_UPDATE",
            "PROFESSION_EQUIPMENT_CHANGED PROFESSION_RESPEC_CONFIRMATION PROVING_GROUNDS_SCORE_UPDATE",
            "PURCHASE_PLOT_RESULT PVPQUEUE_ANYWHERE_SHOW PVPQUEUE_ANYWHERE_UPDATE_AVAILABLE",
            "PVP_BRAWL_INFO_UPDATED PVP_MATCH_ACTIVE PVP_MATCH_COMPLETE PVP_MATCH_INACTIVE",
            "PVP_MATCH_STATE_CHANGED PVP_POWER_UPDATE PVP_RATED_STATS_UPDATE PVP_REWARDS_UPDATE",
            "PVP_ROLE_POPUP_HIDE PVP_ROLE_POPUP_SHOW PVP_ROLE_UPDATE PVP_SPECIAL_EVENT_INFO_UPDATED",
            "PVP_TIMER_UPDATE PVP_TYPES_ENABLED PVP_VEHICLE_INFO_UPDATED PVP_WORLDSTATE_UPDATE QUESTLINE_UPDATE",
            "QUEST_ACCEPTED QUEST_ACCEPT_CONFIRM QUEST_AUTOCOMPLETE QUEST_BOSS_EMOTE QUEST_COMPLETE",
            "QUEST_CURRENCY_LOOT_RECEIVED QUEST_DATA_LOAD_RESULT QUEST_DETAIL QUEST_FINISHED QUEST_GREETING",
            "QUEST_ITEM_UPDATE QUEST_LOG_CRITERIA_UPDATE QUEST_LOG_UPDATE QUEST_LOOT_RECEIVED QUEST_POI_UPDATE",
            "QUEST_PROGRESS QUEST_REMOVED QUEST_SESSION_CREATED QUEST_SESSION_DESTROYED",
            "QUEST_SESSION_ENABLED_STATE_CHANGED QUEST_SESSION_JOINED QUEST_SESSION_LEFT",
            "QUEST_SESSION_MEMBER_CONFIRM QUEST_SESSION_MEMBER_START_RESPONSE QUEST_SESSION_NOTIFICATION",
            "QUEST_TURNED_IN QUEST_WATCH_LIST_CHANGED QUEST_WATCH_UPDATE QUICK_TICKET_SYSTEM_STATUS",
            "QUICK_TICKET_THROTTLE_CHANGED RAF_ENTITLEMENT_DELIVERED RAF_INFO_UPDATED",
            "RAF_RECRUITING_ENABLED_STATUS RAF_REWARD_CLAIM_FAILED RAF_SYSTEM_ENABLED_STATUS",
            "RAF_SYSTEM_INFO_UPDATED RAID_BOSS_EMOTE RAID_BOSS_WHISPER RAID_INSTANCE_WELCOME RAID_ROSTER_UPDATE",
            "RAID_TARGET_UPDATE RAISED_AS_GHOUL READY_CHECK READY_CHECK_CONFIRM READY_CHECK_FINISHED",
            "RECEIVED_ACHIEVEMENT_LIST RECEIVED_ACHIEVEMENT_MEMBER_LIST RECEIVED_HOUSE_LEVEL_REWARDS",
            "RECENT_ALLIES_CACHE_UPDATE RECENT_ALLIES_DATA_READY RECENT_ALLIES_SYSTEM_STATUS_UPDATED",
            "RECENT_ALLY_DATA_UPDATED REJECTED_MATCHMAKING_PARTY_INVITE REMIX_ARTIFACT_ITEM_SPECS_LOADED",
            "REMIX_ARTIFACT_UPDATE REMIX_END_OF_EVENT REMOVE_NEIGHBORHOOD_CHARTER_SIGNATURE REPLACE_ENCHANT",
            "REPLACE_TRADESKILL_ENCHANT REPLICATE_ITEM_LIST_UPDATE REPORT_PLAYER_RESULT REPORT_SCREENSHOT_READY",
            "REQUESTED_GUILD_RENAME_RESULT REQUEST_CEMETERY_LIST_RESPONSE REQUEST_INVITE_CONFIRMATION",
            "REQUIRED_GUILD_RENAME_RESULT RESEARCH_ARTIFACT_COMPLETE RESEARCH_ARTIFACT_DIG_SITE_UPDATED",
            "RESEARCH_ARTIFACT_UPDATE RESURRECT_REQUEST ROLE_CHANGED_INFORM ROLE_POLL_BEGIN",
            "RUNEFORGE_LEGENDARY_CRAFTING_CLOSED RUNEFORGE_LEGENDARY_CRAFTING_OPENED RUNEFORGE_POWER_INFO_UPDATED",
            "RUNE_POWER_UPDATE RUNE_TYPE_UPDATE SAVED_VARIABLES_TOO_LARGE SCENARIO_BONUS_OBJECTIVE_COMPLETE",
            "SCENARIO_BONUS_VISIBILITY_UPDATE SCENARIO_COMPLETED SCENARIO_CRITERIA_SHOW_STATE_UPDATE",
            "SCENARIO_CRITERIA_UPDATE SCENARIO_POI_UPDATE SCENARIO_SPELL_UPDATE SCENARIO_UPDATE",
            "SCRAPPING_MACHINE_ITEM_ADDED SCRAPPING_MACHINE_ITEM_REMOVED SCRAPPING_MACHINE_PENDING_ITEM_CHANGED",
            "SCRAPPING_MACHINE_SCRAPPING_FINISHED SCREENSHOT_FAILED SCREENSHOT_STARTED SCREENSHOT_SUCCEEDED",
            "SCRIPTED_ANIMATIONS_UPDATE SEARCH_DB_LOADED SECURE_TRANSFER_CANCEL",
            "SECURE_TRANSFER_CONFIRM_HOUSING_PURCHASE SECURE_TRANSFER_CONFIRM_SEND_MAIL",
            "SECURE_TRANSFER_CONFIRM_TAKE_MAIL_MONEY SECURE_TRANSFER_CONFIRM_TRADE_ACCEPT",
            "SECURE_TRANSFER_HOUSING_CURRENCY_PURCHASE_CONFIRMATION SELECTED_LOADOUT_CHANGED",
            "SELF_RES_SPELL_CHANGED SEND_MAIL_COD_CHANGED SEND_MAIL_MONEY_CHANGED SETTINGS_HEADER_TEXT_UPDATE",
            "SETTINGS_LOADED SETTINGS_PANEL_OPEN SET_SEEN_PRODUCTS SHARD_TRANSFER SHARD_TRANSFER_CANCELLED",
            "SHARD_TRANSFER_IMMINENT SHIPMENT_CRAFTER_CLOSED SHIPMENT_CRAFTER_INFO SHIPMENT_CRAFTER_OPENED",
            "SHIPMENT_CRAFTER_REAGENT_UPDATE SHIPMENT_UPDATE SHOW_DELVES_COMPANION_CONFIGURATION_UI",
            "SHOW_END_OF_MATCH_UI SHOW_FACTION_SELECT_UI SHOW_HYPERLINK_TOOLTIP SHOW_JOURNEYS_UI",
            "SHOW_LFG_EXPAND_SEARCH_PROMPT SHOW_LOOT_TOAST SHOW_LOOT_TOAST_LEGENDARY_LOOTED",
            "SHOW_LOOT_TOAST_UPGRADE SHOW_NEIGHBORHOOD_OWNERSHIP_TRANSFER_DIALOG SHOW_NEW_PRODUCT_NOTIFICATION",
            "SHOW_PARTY_POSE_UI SHOW_PLAYER_EVICTED_DIALOG SHOW_PVP_FACTION_LOOT_TOAST",
            "SHOW_RATED_PVP_REWARD_TOAST SHOW_STAIR_DIRECTION_CONFIRMATION SHOW_SUBSCRIPTION_INTERSTITIAL",
            "SHOW_SUBTITLE SIMPLE_BROWSER_POPUP SIMPLE_BROWSER_SOCIAL_CALLBACK_INVOKED SIMPLE_BROWSER_WEB_ERROR",
            "SIMPLE_BROWSER_WEB_PROXY_FAILED SIMPLE_CHECKOUT_CLOSED SKILL_LINES_CHANGED",
            "SKILL_LINE_SPECS_RANKS_CHANGED SKILL_LINE_SPECS_UNLOCKED SOCIAL_QUEUE_CONFIG_UPDATED",
            "SOCIAL_QUEUE_UPDATE SOCIAL_UI_FRIENDS_LIST_SYSTEM_STATUS_UPDATED",
            "SOCIAL_UI_RAID_LIST_SYSTEM_STATUS_UPDATED SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED",
            "SOCIAL_UI_SYSTEM_STATUS_UPDATED SOCKET_INFO_ACCEPT SOCKET_INFO_BIND_CONFIRM SOCKET_INFO_CLOSE",
            "SOCKET_INFO_FAILURE SOCKET_INFO_REFUNDABLE_CONFIRM SOCKET_INFO_SUCCESS",
            "SOCKET_INFO_UI_EVENT_REGISTRATION_UPDATE SOCKET_INFO_UPDATE SOULBIND_ACTIVATED",
            "SOULBIND_CONDUIT_COLLECTION_CLEARED SOULBIND_CONDUIT_COLLECTION_REMOVED",
            "SOULBIND_CONDUIT_COLLECTION_UPDATED SOULBIND_CONDUIT_INSTALLED SOULBIND_CONDUIT_UNINSTALLED",
            "SOULBIND_FORGE_INTERACTION_ENDED SOULBIND_FORGE_INTERACTION_STARTED SOULBIND_NODE_LEARNED",
            "SOULBIND_NODE_UNLEARNED SOULBIND_NODE_UPDATED SOULBIND_PATH_CHANGED SOULBIND_PENDING_CONDUIT_CHANGED",
            "SOUNDKIT_FINISHED SOUND_DEVICE_UPDATE SPECIALIZATION_CHANGE_CAST_FAILED SPEC_INVOLUNTARILY_CHANGED",
            "SPEED_UPDATE SPELLS_CHANGED SPELL_ACTIVATION_OVERLAY_GLOW_HIDE SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",
            "SPELL_ACTIVATION_OVERLAY_HIDE SPELL_ACTIVATION_OVERLAY_SHOW SPELL_CONFIRMATION_PROMPT",
            "SPELL_CONFIRMATION_TIMEOUT SPELL_DATA_LOAD_RESULT SPELL_FLYOUT_UPDATE SPELL_POWER_CHANGED",
            "SPELL_PUSHED_TO_ACTIONBAR SPELL_PUSHED_TO_FLYOUT_ON_ACTIONBAR SPELL_RANGE_CHECK_UPDATE",
            "SPELL_TEXT_UPDATE SPELL_UPDATE_CHARGES SPELL_UPDATE_COOLDOWN SPELL_UPDATE_ICON SPELL_UPDATE_USABLE",
            "SPELL_UPDATE_USES STARTER_BUILD_ACTIVATION_FAILED START_AUTOREPEAT_SPELL START_LOOT_ROLL",
            "START_PLAYER_COUNTDOWN START_TIMER STOP_AUTOREPEAT_SPELL STOP_MOVIE STOP_TIMER_OF_TYPE",
            "STORE_FRONT_STATE_UPDATED STREAMING_ICON STREAM_VIEW_MARKER_UPDATED STURDINESS_UPDATE",
            "SUPER_TRACKING_CHANGED SUPER_TRACKING_PATH_UPDATED SURVEY_DELIVERED SYSMSG SYSTEM_VISIBILITY_CHANGED",
            "TABARD_CANSAVE_CHANGED TABARD_SAVE_PENDING TALENTS_INVOLUNTARILY_RESET TALKINGHEAD_CLOSE",
            "TALKINGHEAD_REQUESTED TASK_PROGRESS_UPDATE TAXIMAP_CLOSED TAXIMAP_OPENED TAXI_NODE_STATUS_CHANGED",
            "TIME_PLAYED_MSG TOGGLE_CONSOLE TOKEN_AUCTION_SOLD TOKEN_BUY_CONFIRM_REQUIRED TOKEN_BUY_RESULT",
            "TOKEN_CAN_VETERAN_BUY_UPDATE TOKEN_DISTRIBUTIONS_UPDATED TOKEN_MARKET_PRICE_UPDATED",
            "TOKEN_REDEEM_BALANCE_UPDATED TOKEN_REDEEM_CONFIRM_REQUIRED TOKEN_REDEEM_FRAME_SHOW",
            "TOKEN_REDEEM_GAME_TIME_UPDATED TOKEN_REDEEM_RESULT TOKEN_SELL_CONFIRMED TOKEN_SELL_CONFIRM_REQUIRED",
            "TOKEN_SELL_RESULT TOKEN_STATUS_CHANGED TOOLTIP_DATA_UPDATE TOOLTIP_SHOW_ITEM_COMPARISON TOYS_UPDATED",
            "TRACKABLE_INFO_UPDATE TRACKED_ACHIEVEMENT_LIST_CHANGED TRACKED_ACHIEVEMENT_UPDATE",
            "TRACKED_HOUSE_CHANGED TRACKED_RECIPE_UPDATE TRACKING_TARGET_INFO_UPDATE TRADE_ACCEPT_UPDATE",
            "TRADE_CLOSED TRADE_CURRENCY_CHANGED TRADE_MONEY_CHANGED TRADE_PLAYER_ITEM_CHANGED",
            "TRADE_POTENTIAL_BIND_ENCHANT TRADE_POTENTIAL_REMOVE_TRANSMOG TRADE_REPLACE_ENCHANT TRADE_REQUEST",
            "TRADE_REQUEST_CANCEL TRADE_SHOW TRADE_SKILL_CLOSE TRADE_SKILL_CRAFTING_REAGENT_BONUS_TEXT_UPDATED",
            "TRADE_SKILL_CRAFT_BEGIN TRADE_SKILL_CURRENCY_REWARD_RESULT TRADE_SKILL_DATA_SOURCE_CHANGED",
            "TRADE_SKILL_DATA_SOURCE_CHANGING TRADE_SKILL_DETAILS_UPDATE TRADE_SKILL_FAVORITES_CHANGED",
            "TRADE_SKILL_ITEM_CRAFTED_RESULT TRADE_SKILL_ITEM_UPDATE TRADE_SKILL_LIST_UPDATE",
            "TRADE_SKILL_NAME_UPDATE TRADE_SKILL_SHOW TRADE_TARGET_ITEM_CHANGED TRADE_UPDATE",
            "TRADE_UPDATE_WARNINGS TRAINER_CLOSED TRAINER_DESCRIPTION_UPDATE TRAINER_SERVICE_INFO_NAME_UPDATE",
            "TRAINER_SHOW TRAINER_UPDATE TRAINING_GROUNDS_ENABLED_STATUS_UPDATED TRAIT_COND_INFO_CHANGED",
            "TRAIT_CONFIG_CREATED TRAIT_CONFIG_DELETED TRAIT_CONFIG_LIST_UPDATED TRAIT_CONFIG_UPDATED",
            "TRAIT_NODE_CHANGED TRAIT_NODE_CHANGED_PARTIAL TRAIT_NODE_ENTRY_UPDATED TRAIT_SUB_TREE_CHANGED",
            "TRAIT_SYSTEM_INTERACTION_STARTED TRAIT_SYSTEM_NPC_CLOSED TRAIT_TREE_CHANGED",
            "TRAIT_TREE_CURRENCY_INFO_UPDATED TRANSMOGRIFY_CLOSE TRANSMOGRIFY_ITEM_UPDATE TRANSMOGRIFY_OPEN",
            "TRANSMOGRIFY_SUCCESS TRANSMOGRIFY_UPDATE TRANSMOG_COLLECTION_CAMERA_UPDATE",
            "TRANSMOG_COLLECTION_ITEM_FAVORITE_UPDATE TRANSMOG_COLLECTION_ITEM_UPDATE",
            "TRANSMOG_COLLECTION_SOURCE_ADDED TRANSMOG_COLLECTION_SOURCE_REMOVED TRANSMOG_COLLECTION_UPDATED",
            "TRANSMOG_COSMETIC_COLLECTION_SOURCE_ADDED TRANSMOG_CUSTOM_SETS_CHANGED",
            "TRANSMOG_DISPLAYED_OUTFIT_CHANGED TRANSMOG_OUTFITS_CHANGED TRANSMOG_SEARCH_UPDATED",
            "TRANSMOG_SETS_UPDATE_FAVORITE TRANSMOG_SOURCE_COLLECTABILITY_UPDATE TREASURE_PICKER_CACHE_FLUSH",
            "TRIAL_CAP_REACHED_MONEY TRY_PURCHASE_TO_NODE_PARTIAL_SUCCESS TUTORIAL_COMBAT_EVENT",
            "TUTORIAL_HIGHLIGHT_SPELL TUTORIAL_TRIGGER TUTORIAL_UNHIGHLIGHT_SPELL UI_ERROR_MESSAGE UI_ERROR_POPUP",
            "UI_INFO_MESSAGE UI_MODEL_SCENE_INFO_UPDATED UI_SCALE_CHANGED UNIT_ABSORB_AMOUNT_CHANGED",
            "UNIT_AREA_CHANGED UNIT_ARENA_COOLDOWNS_UPDATE UNIT_ATTACK UNIT_ATTACK_POWER UNIT_ATTACK_SPEED",
            "UNIT_AURA UNIT_AURA_BLOCKED UNIT_AURA_BLOCK_LIST_CLEARED UNIT_CHEAT_TOGGLE_EVENT",
            "UNIT_CLASSIFICATION_CHANGED UNIT_COMBAT UNIT_CONNECTION UNIT_CTR_OPTIONS UNIT_DAMAGE UNIT_DEFENSE",
            "UNIT_DIED UNIT_DISPLAYPOWER UNIT_DISTANCE_CHECK_UPDATE UNIT_ENTERED_VEHICLE UNIT_ENTERING_VEHICLE",
            "UNIT_EXITED_VEHICLE UNIT_EXITING_VEHICLE UNIT_FACTION UNIT_FLAGS UNIT_FORM_CHANGED UNIT_GUILD_LEVEL",
            "UNIT_HAPPINESS UNIT_HEALTH UNIT_HEAL_ABSORB_AMOUNT_CHANGED UNIT_HEAL_PREDICTION",
            "UNIT_INVENTORY_CHANGED UNIT_IN_RANGE_UPDATE UNIT_LEVEL UNIT_LOOT UNIT_MANA UNIT_MAXHEALTH",
            "UNIT_MAXPOWER UNIT_MAX_HEALTH_MODIFIERS_CHANGED UNIT_MODEL_CHANGED UNIT_NAME_UPDATE",
            "UNIT_OTHER_PARTY_CHANGED UNIT_PET UNIT_PET_EXPERIENCE UNIT_PET_TRAINING_POINTS UNIT_PHASE",
            "UNIT_PING_PIN_ADDED UNIT_PING_PIN_REMOVED UNIT_PORTRAIT_UPDATE UNIT_POWER_BAR_HIDE",
            "UNIT_POWER_BAR_SHOW UNIT_POWER_BAR_TIMER_UPDATE UNIT_POWER_FREQUENT UNIT_POWER_POINT_CHARGE",
            "UNIT_POWER_UPDATE UNIT_QUEST_LOG_CHANGED UNIT_RANGEDDAMAGE UNIT_RANGED_ATTACK_POWER UNIT_RESISTANCES",
            "UNIT_SPELLCAST_CHANNEL_START UNIT_SPELLCAST_CHANNEL_STOP UNIT_SPELLCAST_CHANNEL_UPDATE",
            "UNIT_SPELLCAST_DELAYED UNIT_SPELLCAST_EMPOWER_START UNIT_SPELLCAST_EMPOWER_STOP",
            "UNIT_SPELLCAST_EMPOWER_UPDATE UNIT_SPELLCAST_FAILED UNIT_SPELLCAST_FAILED_QUIET",
            "UNIT_SPELLCAST_INTERRUPTED UNIT_SPELLCAST_INTERRUPTIBLE UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
            "UNIT_SPELLCAST_RETICLE_CLEAR UNIT_SPELLCAST_RETICLE_TARGET UNIT_SPELLCAST_SENT UNIT_SPELLCAST_START",
            "UNIT_SPELLCAST_STOP UNIT_SPELLCAST_SUCCEEDED UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED",
            "UNIT_SPELL_HASTE UNIT_STATS UNIT_TARGET UNIT_TARGETABLE_CHANGED UNIT_THREAT_LIST_UPDATE",
            "UNIT_THREAT_SITUATION_UPDATE UPDATE_ACTIVE_BATTLEFIELD UPDATE_ALL_UI_WIDGETS",
            "UPDATE_BATTLEFIELD_SCORE UPDATE_BATTLEFIELD_STATUS UPDATE_BINDINGS UPDATE_BONUS_ACTIONBAR",
            "UPDATE_BULLETIN_BOARD_MEMBER_TYPE UPDATE_BULLETIN_BOARD_ROSTER UPDATE_BULLETIN_BOARD_ROSTER_STATUSES",
            "UPDATE_CHAT_COLOR UPDATE_CHAT_COLOR_NAME_BY_CLASS UPDATE_CHAT_WINDOWS UPDATE_EXHAUSTION",
            "UPDATE_EXTRA_ACTIONBAR UPDATE_FACTION UPDATE_FLOATING_CHAT_WINDOWS UPDATE_INSTANCE_INFO",
            "UPDATE_INVENTORY_ALERTS UPDATE_INVENTORY_DURABILITY UPDATE_LFG_LIST UPDATE_MACROS",
            "UPDATE_MASTER_LOOT_LIST UPDATE_MOUSEOVER_UNIT UPDATE_MULTI_CAST_ACTIONBAR UPDATE_OVERRIDE_ACTIONBAR",
            "UPDATE_PENDING_MAIL UPDATE_POSSESS_BAR UPDATE_SHAPESHIFT_COOLDOWN UPDATE_SHAPESHIFT_FORM",
            "UPDATE_SHAPESHIFT_FORMS UPDATE_SHAPESHIFT_USABLE UPDATE_SPELL_TARGET_ITEM_CONTEXT UPDATE_STEALTH",
            "UPDATE_SUMMONPETS_ACTION UPDATE_TRADESKILL_CAST_STOPPED UPDATE_UI_WIDGET UPDATE_VEHICLE_ACTIONBAR",
            "UPDATE_WEB_TICKET URL_TEXTURE_REQUEST_RESULT USER_WAYPOINT_UPDATED USE_BIND_CONFIRM",
            "USE_COMBINED_BAGS_CHANGED USE_GLYPH USE_NO_REFUND_CONFIRM VARIABLES_LOADED VEHICLE_ANGLE_SHOW",
            "VEHICLE_ANGLE_UPDATE VEHICLE_PASSENGERS_CHANGED VEHICLE_POWER_SHOW VEHICLE_UPDATE",
            "VIEWED_TRANSMOG_OUTFIT_CHANGED VIEWED_TRANSMOG_OUTFIT_SECONDARY_SLOTS_CHANGED",
            "VIEWED_TRANSMOG_OUTFIT_SITUATIONS_CHANGED VIEWED_TRANSMOG_OUTFIT_SLOT_OPTION_CHANGED",
            "VIEWED_TRANSMOG_OUTFIT_SLOT_REFRESH VIEWED_TRANSMOG_OUTFIT_SLOT_SAVE_SUCCESS",
            "VIEW_HOUSES_LIST_RECIEVED VIGNETTES_UPDATED VIGNETTE_MINIMAP_UPDATED",
            "VOICE_CHAT_ACTIVE_INPUT_DEVICE_UPDATED VOICE_CHAT_ACTIVE_OUTPUT_DEVICE_UPDATED",
            "VOICE_CHAT_ACTIVE_VOICE_PROVIDER_CHANGED VOICE_CHAT_AUDIO_CAPTURE_ENERGY",
            "VOICE_CHAT_AUDIO_CAPTURE_STARTED VOICE_CHAT_AUDIO_CAPTURE_STOPPED VOICE_CHAT_CHANNEL_ACTIVATED",
            "VOICE_CHAT_CHANNEL_DEACTIVATED VOICE_CHAT_CHANNEL_DISPLAY_NAME_CHANGED VOICE_CHAT_CHANNEL_JOINED",
            "VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED VOICE_CHAT_CHANNEL_MEMBER_ADDED",
            "VOICE_CHAT_CHANNEL_MEMBER_ENERGY_CHANGED VOICE_CHAT_CHANNEL_MEMBER_GUID_UPDATED",
            "VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ALL_CHANGED VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED",
            "VOICE_CHAT_CHANNEL_MEMBER_REMOVED VOICE_CHAT_CHANNEL_MEMBER_SILENCED_CHANGED",
            "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED VOICE_CHAT_CHANNEL_MEMBER_STT_MESSAGE",
            "VOICE_CHAT_CHANNEL_MEMBER_VOLUME_CHANGED VOICE_CHAT_CHANNEL_MUTE_STATE_CHANGED",
            "VOICE_CHAT_CHANNEL_PTT_CHANGED VOICE_CHAT_CHANNEL_REMOVED VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED",
            "VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED VOICE_CHAT_CHANNEL_VOLUME_CHANGED",
            "VOICE_CHAT_COMMUNICATION_MODE_CHANGED VOICE_CHAT_CONNECTION_SUCCESS VOICE_CHAT_DEAFENED_CHANGED",
            "VOICE_CHAT_DISCORD_SETTINGS_UPDATED VOICE_CHAT_ERROR VOICE_CHAT_INPUT_DEVICES_UPDATED",
            "VOICE_CHAT_LOGIN VOICE_CHAT_LOGOUT VOICE_CHAT_MUTED_CHANGED VOICE_CHAT_OUTPUT_DEVICES_UPDATED",
            "VOICE_CHAT_PENDING_CHANNEL_JOIN_STATE VOICE_CHAT_PTT_BUTTON_PRESSED_STATE_CHANGED",
            "VOICE_CHAT_SILENCED_CHANGED VOICE_CHAT_SPEAK_FOR_ME_ACTIVE_STATUS_UPDATED",
            "VOICE_CHAT_SPEAK_FOR_ME_FEATURE_STATUS_UPDATED VOICE_CHAT_TTS_PLAYBACK_BOOKMARK",
            "VOICE_CHAT_TTS_PLAYBACK_FAILED VOICE_CHAT_TTS_PLAYBACK_FINISHED VOICE_CHAT_TTS_PLAYBACK_STARTED",
            "VOICE_CHAT_TTS_SPEAK_TEXT_UPDATE VOICE_CHAT_TTS_VOICES_UPDATE VOICE_CHAT_VAD_SETTINGS_UPDATED",
            "VOICE_CHAT_VOICE_PROVIDERS_AVAILABLE_CHANGED VOICE_CHAT_VOICE_PROVIDER_CHANGED",
            "VOTE_KICK_REASON_NEEDED WALK_IN_DATA_UPDATE WARBAND_SCENE_FAVORITES_UPDATED WARFRONT_COMPLETED",
            "WARGAME_INVITE_SENT WARGAME_REQUESTED WARGAME_REQUEST_RESPONSE WAR_MODE_STATUS_UPDATE",
            "WAYPOINT_UPDATE WEAPON_ENCHANT_CHANGED WEAPON_SLOT_CHANGED WEATHER_CHANGED",
            "WEEKLY_REWARDS_ITEM_CHANGED WEEKLY_REWARDS_UPDATE WHO_LIST_UPDATE WORLD_CURSOR_TOOLTIP_UPDATE",
            "WORLD_LOOT_OBJECT_INFO_UPDATED WORLD_MAP_OPEN WORLD_PVP_QUEUE WORLD_QUEST_COMPLETED_BY_SPELL",
            "WORLD_STATE_TIMER_START WORLD_STATE_TIMER_STOP WOW_MOUSE_NOT_FOUND ZONE_CHANGED ZONE_CHANGED_INDOORS",
            "ZONE_CHANGED_NEW_AREA",
        },
    widgets = {
        ["AbbreviateConfigAPI"] =
            {
                "GetAbbreviateNumberData SetAbbreviateNumberData",
            },
        ["AbbreviatedNumberFormatterAPI"] =
            {
                "AddBreakpoint ClearBreakpoints Copy GetBreakpoints ResetBreakpoints SetBreakpoints",
            },
        ["DurationTextBindingObjectAPI"] =
            {
                "Assign CanFormatText CanUpdateFontString ClearTextColorCurve Copy Disable Enable GetDuration",
                "GetExpiredText GetFontString GetFormattedText GetFormattedTextColor GetTextColorCurve",
                "GetTimeModifier GetUpdateInterval GetZeroDurationText HasSecretValues IsEnabled SetDuration",
                "SetEnabled SetExpiredText SetFontString SetFormatter SetTextColorCurve SetTextFormat SetTimeModifier",
                "SetToDefaults SetUpdateInterval SetZeroDurationText UpdateFontString",
            },
        ["FrameAPIBlob"] =
            {
                "DrawAll DrawBlob DrawNone EnableMerging EnableSmoothing GetMapID SetBorderAlpha SetBorderScalar",
                "SetBorderTexture SetFillAlpha SetFillTexture SetMapID SetMergeThreshold SetNumSplinePoints",
            },
        ["FrameAPICharacterModelBase"] =
            {
                "ApplySpellVisualKit CanSetUnit FreezeAnimation GetDisplayInfo GetDoBlend GetKeepModelOnHide",
                "HasAnimation PlayAnimKit RefreshCamera RefreshUnit SetAnimation SetBarberShopAlternateForm",
                "SetCamDistanceScale SetCreature SetDisplayInfo SetDoBlend SetItem SetItemAppearance",
                "SetKeepModelOnHide SetPortraitZoom SetRotation SetUnit StopAnimKit ZeroCachedCenterXY",
            },
        ["FrameAPICinematicModel"] =
            {
                "EquipItem InitializeCamera InitializePanCamera RefreshCamera SetAnimOffset SetCameraPosition",
                "SetCameraTarget SetCreatureData SetFacingLeft SetFadeTimes SetHeightFactor SetJumpInfo",
                "SetPanDistance SetSpellVisualKit SetTargetDistance StartPan StopPan UnequipItems",
            },
        ["FrameAPICooldown"] =
            {
                "Clear GetCooldownDisplayDuration GetCooldownDuration GetCooldownTimes GetCountdownAbbrevThreshold",
                "GetCountdownFontString GetCountdownFormatter GetCountdownMillisecondsThreshold GetDrawBling",
                "GetDrawEdge GetDrawSwipe GetEdgeScale GetHideCountdownNumbers GetMinimumCountdownDuration GetReverse",
                "GetRotation GetUseAuraDisplayTime IsPaused Pause Resume SetBlingTexture SetCooldown",
                "SetCooldownDuration SetCooldownFromDurationObject SetCooldownFromExpirationTime SetCooldownUNIX",
                "SetCountdownAbbrevThreshold SetCountdownFont SetCountdownFormatter SetCountdownMillisecondsThreshold",
                "SetDrawBling SetDrawEdge SetDrawSwipe SetEdgeColor SetEdgeScale SetEdgeTexture",
                "SetHideCountdownNumbers SetMinimumCountdownDuration SetPaused SetReverse SetRotation SetSwipeColor",
                "SetSwipeTexture SetTexCoordRange SetUseAuraDisplayTime SetUseCircularEdge",
            },
        ["FrameAPIDressUpModel"] =
            {
                "Dress GetAutoDress GetItemTransmogInfo GetItemTransmogInfoList GetObeyHideInTransmogFlag GetSheathed",
                "GetUseTransmogChoices GetUseTransmogSkin IsGeoReady IsSlotAllowed IsSlotVisible SetAutoDress",
                "SetItemTransmogInfo SetObeyHideInTransmogFlag SetSheathed SetUseTransmogChoices SetUseTransmogSkin",
                "TryOn Undress UndressSlot",
            },
        ["FrameAPIFogOfWarFrame"] =
            {
                "GetFogOfWarBackgroundAtlas GetFogOfWarBackgroundTexture GetFogOfWarMaskAtlas GetFogOfWarMaskTexture",
                "GetMaskScalar GetUiMapID SetFogOfWarBackgroundAtlas SetFogOfWarBackgroundTexture",
                "SetFogOfWarMaskAtlas SetFogOfWarMaskTexture SetMaskScalar SetUiMapID",
            },
        ["FrameAPIModelSceneFrame"] =
            {
                "ClearFog CreateActor GetActorAtIndex GetAllowOverlappedModels GetCameraFarClip GetCameraFieldOfView",
                "GetCameraForward GetCameraNearClip GetCameraPosition GetCameraRight GetCameraUp GetDrawLayer",
                "GetFogColor GetFogFar GetFogNear GetLightAmbientColor GetLightDiffuseColor GetLightDirection",
                "GetLightPosition GetLightType GetNumActors GetViewInsets GetViewTranslation IsLightVisible",
                "Project3DPointTo2D SetAllowOverlappedModels SetCameraFarClip SetCameraFieldOfView SetCameraNearClip",
                "SetCameraOrientationByAxisVectors SetCameraOrientationByYawPitchRoll SetCameraPosition",
                "SetDesaturation SetDrawLayer SetFogColor SetFogFar SetFogNear SetLightAmbientColor",
                "SetLightDiffuseColor SetLightDirection SetLightPosition SetLightType SetLightVisible SetPaused",
                "SetViewInsets SetViewTranslation TakeActor",
            },
        ["FrameAPIModelSceneFrameActor"] =
            {
                "AttachToMount CalculateMountScale DetachFromMount Dress DressPlayerSlot GetAutoDress",
                "GetItemTransmogInfo GetItemTransmogInfoList GetObeyHideInTransmogFlag GetPaused GetSheathed",
                "GetUseTransmogChoices GetUseTransmogSkin IsGeoReady IsSlotAllowed IsSlotVisible",
                "ReleaseFrontEndCharacterDisplays ResetNextHandSlot SetAutoDress",
                "SetFrontEndLobbyModelFromDefaultCharacterDisplay SetItemTransmogInfo SetModelByHyperlink",
                "SetObeyHideInTransmogFlag SetPaused SetSheathed SetSheathedCategory SetUseTransmogChoices",
                "SetUseTransmogSkin Undress UndressSlot UseUnitSheatheCategory",
            },
        ["FrameAPIModelSceneFrameActorBase"] =
            {
                "ClearModel GetActiveBoundingBox GetAlpha GetAnimation GetAnimationBlendOperation",
                "GetAnimationVariation GetDesaturation GetMaxBoundingBox GetModelFileID GetModelPath GetModelUnitGUID",
                "GetParticleOverrideScale GetPitch GetPosition GetRoll GetScale GetSpellVisualKit GetYaw Hide",
                "IsLoaded IsPreferringModelCollisionBounds IsShown IsUsingCenterForOrigin IsVisible PlayAnimationKit",
                "SetAlpha SetAnimation SetAnimationBlendOperation SetDesaturation SetGradientMask",
                "SetGradientMaskWithDyes SetModelByCreatureDisplayID SetModelByFileID SetModelByPath SetModelByUnit",
                "SetModelByUnitCreatureDisplayID SetParticleOverrideScale SetPitch SetPlayerModelFromGlues",
                "SetPosition SetPreferModelCollisionBounds SetRoll SetScale SetShown SetSpellVisualKit",
                "SetUseCenterForOrigin SetYaw Show StopAnimationKit TryOn",
            },
        ["FrameAPINamePlate"] =
            {
                "CanChangeHitTestPoints ClearAllHitTestPoints GetHitTestPoints SetAllHitTestPoints SetHitTestPoints",
                "SetStackingBoundsFrame",
            },
        ["FrameAPIQuestPOI"] =
            {
                "GetNumTooltips GetTooltipIndex UpdateMouseOverTooltip",
            },
        ["FrameAPIScenarioPOI"] =
            {
                "GetScenarioTooltipText UpdateMouseOverTooltip",
            },
        ["FrameAPISimpleCheckout"] =
            {
                "CancelOpenCheckout ClearFocus CloseCheckout CopyExternalLink OpenCheckout OpenExternalLink SetFocus",
                "SetZoom",
            },
        ["FrameAPITabardModel"] =
            {
                "GetLowerBackgroundFileName GetLowerBorderFile GetLowerEmblemFile GetUpperBackgroundFileName",
                "GetUpperBorderFile GetUpperEmblemFile",
            },
        ["FrameAPITabardModelBase"] =
            {
                "CanSaveTabardNow CycleVariation GetLowerEmblemTexture GetUpperEmblemTexture InitializeTabardColors",
                "IsGuildTabard Save",
            },
        ["FrameAPITooltip"] =
            {
                "AddFontStrings ClearPadding GetLeftLine GetMinimumWidth GetPadding GetRightLine SetMinimumWidth",
                "SetPadding SetText",
            },
        ["FrameAPIUnitPositionFrame"] =
            {
                "AddUnit ClearUnits FinalizeUnits GetMouseOverUnits GetPlayerPingScale GetUiMapID SetPlayerPingScale",
                "SetPlayerPingTexture SetUiMapID SetUnitColor StartPlayerPing StopPlayerPing",
            },
        ["HousingCatalogSearcherAPI"] =
            {
                "GetAllSearchItems GetCatalogSearchResults GetEditorModeContext GetFilterTagStatus",
                "GetFilteredCategoryID GetFilteredSubcategoryID GetNumSearchItems GetSearchCount GetSearchText",
                "GetSortType IsAllowedIndoorsActive IsAllowedOutdoorsActive IsBaseVariantOnlyActive IsCollectedActive",
                "IsCustomizableOnlyActive IsFirstAcquisitionBonusOnlyActive IsSearchInProgress IsStoredOnlyActive",
                "IsUncollectedActive RunSearch SetAllInFilterTagGroup SetAllowedIndoors SetAllowedOutdoors",
                "SetAutoUpdateOnParamChanges SetBaseVariantOnly SetCollected SetCustomizableOnly SetEditorModeContext",
                "SetFilterTagStatus SetFilteredCategoryID SetFilteredSubcategoryID SetFirstAcquisitionBonusOnly",
                "SetResultsUpdatedCallback SetSearchText SetSortType SetStoredOnly SetUncollected",
                "ToggleAllowedIndoors ToggleAllowedOutdoors ToggleBaseVariantOnly ToggleCollected",
                "ToggleCustomizableOnly ToggleFilterTag ToggleFirstAcquisitionBonusOnly ToggleStoredOnly",
                "ToggleUncollected",
            },
        ["HousingFixturePointFrameAPI"] =
            {
                "HasAttachedFixture IsSelected IsValid Select SetUpdateCallback",
            },
        ["HousingLayoutPinFrameAPI"] =
            {
                "CanMove CanRemove CanRotate Drag GetDoorConnectionInfo GetPinType GetRoomGUID GetRoomName",
                "IsAnyPartOfRoomSelected IsConnectedToDraggingRoom IsOccupiedDoor IsPartOfDraggingRoom IsSelected",
                "IsValid IsValidForSelectedFloorplan Select SetUpdateCallback",
            },
        ["LuaColorCurveObjectAPI"] =
            {
                "AddPoint ClearPoints Copy Evaluate EvaluateUnpacked GetPoint GetPointCount GetPoints RemovePoint",
                "SetPoints SetToDefaults",
            },
        ["LuaCurveObjectAPI"] =
            {
                "AddPoint ClearPoints Copy Evaluate GetPoint GetPointCount GetPoints RemovePoint SetPoints",
                "SetToDefaults",
            },
        ["LuaCurveObjectBaseAPI"] =
            {
                "GetType HasSecretValues SetType",
            },
        ["LuaDurationClockObjectAPI"] =
            {
                "GetTime",
            },
        ["LuaDurationManualClockAPI"] =
            {
                "AdvanceTime ResetTime RewindTime SetTime",
            },
        ["LuaDurationObjectAPI"] =
            {
                "Assign Copy EvaluateElapsedDuration EvaluateElapsedPercent EvaluateRemainingDuration",
                "EvaluateRemainingPercent EvaluateTotalDuration FormatElapsedDuration FormatRemainingDuration",
                "FormatTotalDuration GetClock GetClockTime GetElapsedDuration GetElapsedPercent GetEndTime GetModRate",
                "GetRemainingDuration GetRemainingPercent GetStartTime GetTotalDuration HasExpired HasSecretValues",
                "HasStarted IsActive IsZero Reset SetClock SetTimeFromEnd SetTimeFromStart SetTimeSpan SetToDefaults",
            },
        ["LuaLocaleContextAPI"] =
            {
                "CompareStrings FindBreaks FindStringMatches FoldCase FormatCurrency FormatDate FormatDateTime",
                "FormatNumber FormatTime GetCurrencyName GetDisplayName GetLocale GetSortKey Length ParseCurrency",
                "ParseNumber SelectPlural SetLocale ToLower ToTitle ToUpper TransformLocale",
            },
        ["MinimapFrameAPI"] =
            {
                "GetPingPosition GetZoom GetZoomLevels PingLocation SetArchBlobInsideAlpha SetArchBlobInsideTexture",
                "SetArchBlobOutsideAlpha SetArchBlobOutsideTexture SetArchBlobRingAlpha SetArchBlobRingScalar",
                "SetArchBlobRingTexture SetIconScale SetMaskTexture SetQuestBlobInsideAlpha SetQuestBlobInsideTexture",
                "SetQuestBlobOutsideAlpha SetQuestBlobOutsideTexture SetQuestBlobRingAlpha SetQuestBlobRingScalar",
                "SetQuestBlobRingTexture SetTaskBlobInsideAlpha SetTaskBlobInsideTexture SetTaskBlobOutsideAlpha",
                "SetTaskBlobOutsideTexture SetTaskBlobRingAlpha SetTaskBlobRingScalar SetTaskBlobRingTexture",
                "SetUsingSoftCursor SetZoom UpdateBlips UpdateMouseoverAtPoint",
            },
        ["NumericFormatterAPI"] =
            {
                "FormatNumber",
            },
        ["NumericRuleFormatterAPI"] =
            {
                "AddBreakpoint ClearBreakpoints Copy GetBreakpoints SetBreakpoints",
            },
        ["SecondsFormatterAPI"] =
            {
                "CanApproximate CanRoundUpIntervals CanRoundUpLastUnit EvaluateDesiredUnitCount EvaluateMaxInterval",
                "EvaluateMinInterval Format FormatZero GetApproximationSeconds GetConvertToLower",
                "GetDefaultAbbreviation GetDesiredUnitCount GetDesiredUnitCountCurve GetMaxInterval",
                "GetMaxIntervalCurve GetMillisecondsThreshold GetMinInterval GetMinIntervalCurve GetRounding",
                "GetStripIntervalWhitespace Reset SetApproximationSeconds SetCanRoundUpIntervals",
                "SetCanRoundUpLastUnit SetConvertToLower SetDefaultAbbreviation SetDesiredUnitCount",
                "SetDesiredUnitCountCurve SetMaxInterval SetMaxIntervalCurve SetMillisecondsThreshold SetMinInterval",
                "SetMinIntervalCurve SetRounding SetStripIntervalWhitespace",
            },
        ["SimpleAnimAPI"] =
            {
                "GetDuration GetElapsed GetEndDelay GetOrder GetProgress GetRegionParent GetScript GetSmoothProgress",
                "GetSmoothing GetStartDelay GetTarget HasScript HookScript IsDelaying IsDone IsPaused IsPlaying",
                "IsStopped Pause Play Restart SetChildKey SetDuration SetEndDelay SetOrder SetParent SetPlaying",
                "SetScript SetSmoothProgress SetSmoothing SetStartDelay SetTarget SetTargetKey SetTargetName",
                "SetTargetParent Stop",
            },
        ["SimpleAnimAlphaAPI"] =
            {
                "GetFromAlpha GetToAlpha SetFromAlpha SetToAlpha",
            },
        ["SimpleAnimFlipBookAPI"] =
            {
                "GetFlipBookColumns GetFlipBookFrameHeight GetFlipBookFrameWidth GetFlipBookFrames GetFlipBookRows",
                "SetFlipBookColumns SetFlipBookFrameHeight SetFlipBookFrameWidth SetFlipBookFrames SetFlipBookRows",
            },
        ["SimpleAnimGroupAPI"] =
            {
                "CreateAnimation Finish GetAnimationSpeedMultiplier GetAnimations GetDuration GetElapsed GetLoopState",
                "GetLooping GetProgress GetScript HasScript HookScript IsDone IsPaused IsPendingFinish IsPlaying",
                "IsReverse IsSetToFinalAlpha Pause Play RemoveAnimations Restart SetAnimationSpeedMultiplier",
                "SetLooping SetPlaying SetScript SetToFinalAlpha Stop",
            },
        ["SimpleAnimPathAPI"] =
            {
                "CreateControlPoint GetControlPoints GetCurveType GetMaxControlPointOrder SetCurveType",
            },
        ["SimpleAnimRadialProgressAPI"] =
            {
                "GetFromPercent GetToPercent SetFromPercent SetToPercent",
            },
        ["SimpleAnimRotationAPI"] =
            {
                "GetDegrees GetOrigin GetRadians SetDegrees SetOrigin SetRadians",
            },
        ["SimpleAnimScaleAPI"] =
            {
                "GetOrigin GetScale GetScaleFrom GetScaleTo SetOrigin SetScale SetScaleFrom SetScaleTo",
            },
        ["SimpleAnimTextureCoordTranslationAPI"] =
            {
                "GetOffset SetOffset",
            },
        ["SimpleAnimTranslationAPI"] =
            {
                "GetOffset SetOffset",
            },
        ["SimpleAnimVertexColorAPI"] =
            {
                "GetEndColor GetStartColor SetEndColor SetStartColor",
            },
        ["SimpleAnimatableObjectAPI"] =
            {
                "CreateAnimationGroup GetAnimationGroups StopAnimating",
            },
        ["SimpleBrowserAPI"] =
            {
                "ClearFocus CopyExternalLink DeleteCookies NavigateBack NavigateForward NavigateHome NavigateReload",
                "NavigateStop OpenExternalLink OpenTicket SetFocus SetZoom",
            },
        ["SimpleButtonAPI"] =
            {
                "ClearDisabledTexture ClearHighlightTexture ClearNormalTexture ClearPushedTexture Click Disable",
                "Enable GetButtonState GetDisabledFontObject GetDisabledTexture GetFontString GetHighlightFontObject",
                "GetHighlightTexture GetMotionScriptsWhileDisabled GetNormalFontObject GetNormalTexture",
                "GetPushedTextOffset GetPushedTexture GetText GetTextHeight GetTextWidth IsEnabled RegisterForClicks",
                "RegisterForMouse SetButtonState SetDisabledAtlas SetDisabledFontObject SetDisabledTexture SetEnabled",
                "SetFontString SetFormattedText SetHighlightAtlas SetHighlightFontObject SetHighlightTexture",
                "SetMotionScriptsWhileDisabled SetNormalAtlas SetNormalFontObject SetNormalTexture SetPushedAtlas",
                "SetPushedTextOffset SetPushedTexture SetText",
            },
        ["SimpleCheckboxAPI"] =
            {
                "GetChecked GetCheckedTexture GetDisabledCheckedTexture SetChecked SetCheckedTexture",
                "SetDisabledCheckedTexture",
            },
        ["SimpleColorSelectAPI"] =
            {
                "ClearColorWheelTexture GetColorAlpha GetColorAlphaTexture GetColorAlphaThumbTexture GetColorHSV",
                "GetColorRGB GetColorValueTexture GetColorValueThumbTexture GetColorWheelTexture",
                "GetColorWheelThumbTexture SetColorAlpha SetColorAlphaTexture SetColorAlphaThumbTexture SetColorHSV",
                "SetColorRGB SetColorValueTexture SetColorValueThumbTexture SetColorWheelTexture",
                "SetColorWheelThumbTexture",
            },
        ["SimpleControlPointAPI"] =
            {
                "GetOffset GetOrder SetOffset SetOrder SetParent",
            },
        ["SimpleEditBoxAPI"] =
            {
                "AddHistoryLine ClearFocus ClearHighlightText ClearHistory Disable Enable GetAltArrowKeyMode",
                "GetBlinkSpeed GetCursorPosition GetDisplayText GetFont GetFontObject GetHighlightColor",
                "GetHistoryLines GetIndentedWordWrap GetInputLanguage GetJustifyH GetJustifyV GetMaxBytes",
                "GetMaxLetters GetNumLetters GetNumLines GetNumber GetShadowColor GetShadowOffset GetSpacing GetText",
                "GetTextColor GetTextInsets GetUTF8CursorPosition GetVisibleTextByteLimit HasFocus HasText",
                "HighlightText Insert IsAlphabeticOnly IsAutoFocus IsCountInvisibleLetters IsEnabled",
                "IsInIMECompositionMode IsMultiLine IsNumeric IsNumericFullRange IsPassword IsSecureText",
                "ResetInputMode SetAlphabeticOnly SetAltArrowKeyMode SetAutoFocus SetBlinkSpeed",
                "SetCountInvisibleLetters SetCursorPosition SetEnabled SetFocus SetFont SetFontObject",
                "SetHighlightColor SetHistoryLines SetIndentedWordWrap SetJustifyH SetJustifyV SetMaxBytes",
                "SetMaxLetters SetMultiLine SetNumber SetNumeric SetNumericFullRange SetPassword SetSecureText",
                "SetSecurityDisablePaste SetSecurityDisableSetText SetShadowColor SetShadowOffset SetSpacing SetText",
                "SetTextColor SetTextInsets SetVisibleTextByteLimit ToggleInputLanguage",
            },
        ["SimpleFontAPI"] =
            {
                "CopyFontObject GetAlpha GetFont GetFontHeight GetFontObject GetFontObjectForAlphabet",
                "GetIndentedWordWrap GetJustifyH GetJustifyV GetShadowColor GetShadowOffset GetSpacing GetTextColor",
                "SetAlpha SetFont SetFontHeight SetFontObject SetIndentedWordWrap SetJustifyH SetJustifyV",
                "SetShadowColor SetShadowOffset SetSpacing SetTextColor",
            },
        ["SimpleFontStringAPI"] =
            {
                "CalculateScreenAreaFromCharacterSpan CanNonSpaceWrap CanWordWrap ClearAlphaGradient ClearText",
                "FindCharacterIndexAtCoordinate GetAlphaGradient GetFieldSize GetFont GetFontHeight GetFontObject",
                "GetIndentedWordWrap GetJustifyH GetJustifyV GetLineHeight GetMaxLines GetNumLines GetRotation",
                "GetScaleAnimationMode GetShadowColor GetShadowOffset GetSmoothScaling GetSpacing GetStringHeight",
                "GetStringWidth GetText GetTextColor GetTextScale GetUnboundedStringWidth",
                "GetUnboundedStringWidthForText GetWrappedWidth IsTruncated OnColorsUpdated SetAlphaGradient",
                "SetDesaturateEmbeddedTextures SetFixedColor SetFont SetFontHeight SetFontObject SetFormattedText",
                "SetIndentedWordWrap SetJustifyH SetJustifyV SetMaxLines SetNonSpaceWrap SetRotation",
                "SetScaleAnimationMode SetShadowColor SetShadowOffset SetSmoothScaling SetSpacing SetText",
                "SetTextColor SetTextHeight SetTextScale SetTextToFit SetWordWrap",
            },
        ["SimpleFrameAPI"] =
            {
                "AbortDrag AddRoleset CanChangeAttribute ClearAlphaGradient ClearAttribute ClearAttributes",
                "CreateFontString CreateLine CreateMaskTexture CreateTexture CreateVectorGraphics DesaturateHierarchy",
                "DisableDrawLayer DoesClipChildren DoesHyperlinkPropagateToParent EnableDrawLayer EnableGamePadButton",
                "EnableGamePadStick EnableKeyboard ExecuteAttribute GetAlpha GetAttribute GetBoundsRect GetChildren",
                "GetClampRectInsets GetDontSavePosition GetEffectiveAlpha GetEffectiveScale",
                "GetEffectivelyFlattensRenderLayers GetFlattensRenderLayers GetFrameLevel GetFrameStrata",
                "GetHighestFrameLevel GetHitRectInsets GetHyperlinksEnabled GetID GetNumChildren GetNumRegions",
                "GetOnUpdateMode GetPropagateKeyboardInput GetRaisedFrameLevel GetRegions GetResizeBounds",
                "GetRolesetNames GetScale GetWindow HasAlphaGradient HasFixedFrameLevel HasFixedFrameStrata Hide",
                "InterceptStartDrag IsClampedToScreen IsDrawLayerEnabled IsEventRegistered IsFrameBuffer",
                "IsGamePadButtonEnabled IsGamePadStickEnabled IsHighlightLocked IsIgnoringChildrenForBounds",
                "IsIgnoringParentAlpha IsIgnoringParentScale IsKeyboardEnabled IsMovable IsObjectLoaded IsResizable",
                "IsRolesetFiltered IsShown IsToplevel IsUserPlaced IsUsingParentLevel IsVisible LockHighlight Lower",
                "Raise RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForDrag RegisterUnitEvent",
                "RegisterUnitEventCallback RemoveRoleset ResizeToBoundsRect RotateTextures SetAlpha",
                "SetAlphaFromBoolean SetAlphaGradient SetAttribute SetAttributeNoHandler SetClampRectInsets",
                "SetClampedToScreen SetClipsChildren SetDontSavePosition SetDrawLayerEnabled SetFixedFrameLevel",
                "SetFixedFrameStrata SetFlattensRenderLayers SetFrameLevel SetFrameStrata SetHighlightLocked",
                "SetHitRectInsets SetHyperlinkPropagateToParent SetHyperlinksEnabled SetID SetIgnoreParentAlpha",
                "SetIgnoreParentScale SetIgnoringChildrenForBounds SetIsFrameBuffer SetMovable SetOnUpdateMode",
                "SetPropagateKeyboardInput SetResizable SetResizeBounds SetRolesets SetScale SetShown SetToplevel",
                "SetUserPlaced SetUsingParentLevel SetWindow Show StartMoving StartSizing StopMovingOrSizing",
                "UnlockHighlight UnregisterAllEvents UnregisterEvent",
            },
        ["SimpleFrameScriptObjectAPI"] =
            {
                "AddAccessRestrictions AddForbiddenAspects AddSecretAspect CanBeAccessedInContext",
                "GetAccessRestrictions GetForbiddenAspects GetInheritableForbiddenAspects GetName GetObjectTable",
                "GetObjectType HasAccessConstraints HasAnyAccessRestrictions HasAnyForbiddenAspects",
                "HasAnySecretAspect HasSecretAspect HasSecretValues IsForbidden IsObjectType IsPreventingSecretValues",
                "SetForbidden SetToDefaults",
            },
        ["SimpleHTMLAPI"] =
            {
                "GetContentHeight GetFont GetFontObject GetHyperlinkFormat GetIndentedWordWrap GetJustifyH",
                "GetJustifyV GetShadowColor GetShadowOffset GetSpacing GetTextColor GetTextData SetFont SetFontObject",
                "SetHyperlinkFormat SetIndentedWordWrap SetJustifyH SetJustifyV SetShadowColor SetShadowOffset",
                "SetSpacing SetText SetTextColor",
            },
        ["SimpleLineAPI"] =
            {
                "ClearAllPoints GetEndPoint GetHitRectThickness GetStartPoint GetThickness SetEndPoint",
                "SetHitRectThickness SetStartPoint SetThickness",
            },
        ["SimpleMapSceneAPI"] =
            {
                "GetMaxCharacterSlotCount GetModelDrawLayer GetViewInsets SetModelDrawLayer SetViewInsets",
            },
        ["SimpleMessageFrameAPI"] =
            {
                "AddMessage Clear GetFadeDuration GetFadePower GetFading GetFont GetFontObject GetFontStringByID",
                "GetIndentedWordWrap GetInsertMode GetJustifyH GetJustifyV GetShadowColor GetShadowOffset GetSpacing",
                "GetTextColor GetTimeVisible HasMessageByID ResetMessageFadeByID SetFadeDuration SetFadePower",
                "SetFading SetFont SetFontObject SetIndentedWordWrap SetInsertMode SetJustifyH SetJustifyV",
                "SetShadowColor SetShadowOffset SetSpacing SetTextColor SetTimeVisible",
            },
        ["SimpleModelAPI"] =
            {
                "AdvanceTime ClearFog ClearModel ClearTransform GetCameraDistance GetCameraFacing GetCameraPosition",
                "GetCameraRoll GetCameraTarget GetDesaturation GetFacing GetFogColor GetFogFar GetFogNear GetLight",
                "GetModelAlpha GetModelDrawLayer GetModelFileID GetModelScale GetPaused GetPitch GetPosition GetRoll",
                "GetShadowEffect GetViewInsets GetViewTranslation GetWorldScale HasAttachmentPoints HasCustomCamera",
                "IsUsingModelCenterToTransform MakeCurrentCameraCustom ReplaceIconTexture SetCamera SetCameraDistance",
                "SetCameraFacing SetCameraPosition SetCameraRoll SetCameraTarget SetCustomCamera SetDesaturation",
                "SetFacing SetFogColor SetFogFar SetFogNear SetGlow SetGradientMask SetLight SetModel SetModelAlpha",
                "SetModelDrawLayer SetModelScale SetParticlesEnabled SetPaused SetPitch SetPosition SetRoll",
                "SetSequence SetSequenceTime SetShadowEffect SetTransform SetUseGBuffer SetViewInsets",
                "SetViewTranslation TransformCameraSpaceToModelSpace UseModelCenterToTransform",
            },
        ["SimpleModelFFXAPI"] =
            {
                "AddCharacterLight AddLight AddPetLight ResetLights",
            },
        ["SimpleMovieAPI"] =
            {
                "EnableSubtitles StartMovie StartMovieByName StopMovie",
            },
        ["SimpleObjectAPI"] =
            {
                "ClearParentKey GetDebugName GetParent GetParentKey SetParentKey",
            },
        ["SimpleOffScreenFrameAPI"] =
            {
                "ApplySnapshot Flush GetMaxSnapshots IsSnapshotValid SetMaxSnapshots TakeSnapshot TestPrintToFile",
                "UsesNPOT",
            },
        ["SimpleRegionAPI"] =
            {
                "GetAlpha GetDrawLayer GetEffectiveScale GetScale GetVertexColor IsIgnoringParentAlpha",
                "IsIgnoringParentScale IsObjectLoaded SetAlpha SetAlphaFromBoolean SetDrawLayer SetIgnoreParentAlpha",
                "SetIgnoreParentScale SetScale SetVertexColor SetVertexColorFromBoolean",
            },
        ["SimpleScriptRegionAPI"] =
            {
                "CanChangeProtectedState CanPropagateMouseClicks CanPropagateMouseMotion ClearScripts CollapsesLayout",
                "EnableMouse EnableMouseMotion EnableMouseWheel FocusEnter FocusExit GetBottom GetCenter GetHeight",
                "GetLeft GetRect GetRight GetRoundLayoutToNearestPixel GetScaledRect GetScript GetSize",
                "GetSourceLocation GetTop GetWidth HasScript Hide HookScript Intersects IsAnchoringRestricted",
                "IsAnchoringSecret IsCollapsed IsDragging IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled",
                "IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsProtected IsRectValid IsShown IsVisible",
                "MouseDown MouseUp SetCollapsesLayout SetMouseClickEnabled SetMouseMotionEnabled SetParent",
                "SetPassThroughButtons SetPropagateMouseClicks SetPropagateMouseMotion SetRoundLayoutToNearestPixel",
                "SetScript SetShown ShouldButtonPassThrough Show",
            },
        ["SimpleScriptRegionResizingAPI"] =
            {
                "AdjustPointsOffset ClearAllPoints ClearPoint ClearPointsOffset GetNumPoints GetPoint GetPointByName",
                "SetAllPoints SetHeight SetPoint SetPointsOffset SetSize SetWidth",
            },
        ["SimpleScrollFrameAPI"] =
            {
                "GetHorizontalScroll GetHorizontalScrollRange GetScrollChild GetVerticalScroll GetVerticalScrollRange",
                "SetHorizontalScroll SetScrollChild SetVerticalScroll UpdateScrollChildRect",
            },
        ["SimpleSliderAPI"] =
            {
                "Disable Enable GetMinMaxValues GetObeyStepOnDrag GetOrientation GetStepsPerPage GetThumbTexture",
                "GetValue GetValueStep IsDraggingThumb IsEnabled SetEnabled SetMinMaxValues SetObeyStepOnDrag",
                "SetOrientation SetStepsPerPage SetThumbTexture SetValue SetValueStep",
            },
        ["SimpleStatusBarAPI"] =
            {
                "GetFillStyle GetInterpolatedValue GetMinMaxValues GetOrientation GetRenderMode GetReverseFill",
                "GetRotatesTexture GetStatusBarColor GetStatusBarDesaturation GetStatusBarTexture GetTimerDuration",
                "GetValue IsInterpolating IsStatusBarDesaturated SetColorFill SetFillStyle SetMinMaxValues",
                "SetOrientation SetRenderMode SetReverseFill SetRotatesTexture SetStatusBarColor",
                "SetStatusBarDesaturated SetStatusBarDesaturation SetStatusBarTexture SetTimerDuration",
                "SetToTargetValue SetValue",
            },
        ["SimpleTextureAPI"] =
            {
                "AddMaskTexture GetMaskTexture GetNumMaskTextures RemoveMaskTexture",
            },
        ["SimpleTextureBaseAPI"] =
            {
                "ClearRadialProgressBar ClearSVG ClearTextureSlice ClearVertexOffsets GetAtlas GetBlendMode",
                "GetDesaturation GetHorizTile GetRadialProgressBarEndOffset GetRadialProgressBarFeather",
                "GetRadialProgressBarPercent GetRadialProgressBarReverse GetRadialProgressBarStartOffset GetRotation",
                "GetTexCoord GetTexelSnappingBias GetTexture GetTextureFileID GetTextureFilePath",
                "GetTextureSliceMargins GetTextureSliceMode GetVertTile GetVertexOffset IsBlockingLoadRequested",
                "IsDesaturated IsSnappingToPixelGrid ResetTexCoord SetAtlas SetBlendMode SetBlockingLoadsRequested",
                "SetColorTexture SetDesaturated SetDesaturation SetGradient SetHorizTile SetMask",
                "SetRadialProgressBarEndOffset SetRadialProgressBarFeather SetRadialProgressBarPercent",
                "SetRadialProgressBarReverse SetRadialProgressBarStartOffset SetRotation SetSVG SetSnapToPixelGrid",
                "SetSpriteSheetCell SetTexCoord SetTexelSnappingBias SetTexture SetTextureSliceMargins",
                "SetTextureSliceMode SetVertTile SetVertexOffset",
            },
        ["SimpleVectorGraphicsAPI"] =
            {
                "ClearSVG GetSVGFileID HasSVG SetSVG",
            },
        ["TimedSignalMapAPI"] =
            {
                "CancelAllSignals CancelSignal GetNextSignal GetSignalCount GetSignalTime HasSignal SignalAfter",
                "SignalAt",
            },
        ["UnitHealPredictionCalculatorAPI"] =
            {
                "EvaluateCurrentHealthPercent EvaluateMissingHealthPercent GetCurrentHealth GetCurrentHealthPercent",
                "GetDamageAbsorbClampMode GetDamageAbsorbs GetHealAbsorbClampMode GetHealAbsorbMode GetHealAbsorbs",
                "GetIncomingHealClampMode GetIncomingHealOverflowPercent GetIncomingHeals GetMaximumDamageAbsorbs",
                "GetMaximumHealAbsorbs GetMaximumHealth GetMaximumHealthMode GetMaximumIncomingHeals GetMissingHealth",
                "GetMissingHealthPercent GetPredictedValues GetTotalDamageAbsorbs GetTotalHealAbsorbs",
                "GetTotalIncomingHeals GetTotalIncomingHealsFromHealer HasSecretValues Reset ResetPredictedValues",
                "SetDamageAbsorbClampMode SetHealAbsorbClampMode SetHealAbsorbMode SetIncomingHealClampMode",
                "SetIncomingHealOverflowPercent SetMaximumHealthMode SetPredictedValues SetToDefaults",
            },
    },
    enums = {
        AddOnRestrictionState = { Activating = 1, Active = 2, Inactive = 0 },
        AddOnRestrictionType = { ChallengeMode = 2, Chat = 5, Combat = 0, Encounter = 1, Map = 4, PvPMatch = 3 },
        RegisterAddonMessagePrefixResult = { DuplicatePrefix = 1, InvalidPrefix = 2, MaxPrefixes = 3, Success = 0 },
        SendAddonMessageResult = { AddOnMessageLockdown = 11, AddonMessageThrottle = 3, ChannelThrottle = 8, GeneralError = 9, InvalidChannel = 7, InvalidChatType = 4, InvalidMessage = 2, InvalidPrefix = 1, NotInGroup = 5, NotInGuild = 10, Success = 0, TargetOffline = 12, TargetRequired = 6 },
    },
}
