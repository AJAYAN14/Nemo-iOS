import Foundation

/// 数据导出与导入管理器
///
/// 负责将本地学习进度、打卡记录、错题、测验记录、收藏题目与设置导出为跨端兼容的 Schema v2 JSON（支持 GZIP+Base64 压缩），
/// 以及提供 Dry-Run 导入预览、智能合并（MERGE）、完全覆盖（REPLACE）与失败设置回滚。
public actor DataExportManager {
    public static let shared = DataExportManager()

    private let learningStorage: LearningLocalStorage
    private let dictionaryStorage: DictionaryLocalStorage
    private let supplementalStorage: BackupSupplementalStorage
    private let defaultsSuiteName: String?

    public init(
        learningStorage: LearningLocalStorage = .shared,
        dictionaryStorage: DictionaryLocalStorage = .shared,
        supplementalStorage: BackupSupplementalStorage = .shared,
        defaultsSuiteName: String? = nil
    ) {
        self.learningStorage = learningStorage
        self.dictionaryStorage = dictionaryStorage
        self.supplementalStorage = supplementalStorage
        self.defaultsSuiteName = defaultsSuiteName
    }

    @MainActor
    private func resolveDefaults(suiteName: String?) -> UserDefaults {
        if let suiteName, let custom = UserDefaults(suiteName: suiteName) {
            return custom
        }
        return .standard
    }

    // MARK: - 补充设置存储键名（与 Android ExportAppSettings 对应）

    private enum ExtraSettingsKeys {
        static let testQuestionCount = "settings_test_question_count"
        static let testTimeLimitMinutes = "settings_test_time_limit_minutes"
        static let testShuffleQuestions = "settings_test_shuffle_questions"
        static let testShuffleOptions = "settings_test_shuffle_options"
        static let testAutoAdvance = "settings_test_auto_advance"
        static let testPrioritizeWrong = "settings_test_prioritize_wrong"
        static let testPrioritizeNew = "settings_test_prioritize_new"
        static let testQuestionSource = "settings_test_question_source"
        static let testWrongAnswerRemovalThreshold = "settings_test_wrong_answer_removal_threshold"
        static let testContentType = "settings_test_content_type"
        static let testSelectedWordLevels = "settings_test_selected_word_levels"
        static let testSelectedGrammarLevels = "settings_test_selected_grammar_levels"
        static let aiWorkshopDifficulty = "settings_ai_workshop_difficulty"
        static let aiReadingTheme = "settings_ai_reading_theme"
        static let aiReadingDifficulty = "settings_ai_reading_difficulty"
    }

    // MARK: - 导出接口

    /// 导出当前学习数据为字符串（可选择是否 GZIP+Base64 压缩）
    public func exportDataString(userId: String = "default_user", isCompressed: Bool = true) async throws -> String {
        let exportData = try await buildExportData(userId: userId)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let jsonData = try encoder.encode(exportData)
        guard let jsonString = String(data: jsonData, encoding: .utf8) else {
            throw BackupCompressionError.invalidUtf8Encoding
        }

        if isCompressed {
            return try BackupCompression.compress(jsonString)
        }
        return jsonString
    }

    /// 导出当前学习数据为 Data
    public func exportDataBytes(userId: String = "default_user", isCompressed: Bool = true) async throws -> Data {
        let content = try await exportDataString(userId: userId, isCompressed: isCompressed)
        guard let data = content.data(using: .utf8) else {
            throw BackupCompressionError.invalidUtf8Encoding
        }
        return data
    }

    /// 构建完整的跨端导出数据结构
    public func buildExportData(userId: String = "default_user") async throws -> NemoExportData {
        let allWords = try await dictionaryStorage.loadWords()
        let allGrammars = try await dictionaryStorage.loadGrammars()
        let wordMapById = Dictionary(allWords.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let grammarMapById = Dictionary(allGrammars.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let wordStates = try await learningStorage.getAllStudyStates()
        let grammarStates = try await learningStorage.getAllGrammarStudyStates()
        let dailyRecords = try await learningStorage.getAllRecords()
        let supplemental = await supplementalStorage.loadSnapshot()

        // 1. 筛选并导出单词学习进度
        let exportedWords: [BackupWordProgress] = wordStates.values
            .sorted { $0.wordId < $1.wordId }
            .compactMap { state in
                let deletedMeta = supplemental.wordDeletedMeta[state.wordId]
                let isDeleted = deletedMeta?.isDeleted ?? false
                let shouldExport = state.repetitionCount > 0 ||
                    state.isFavorite ||
                    state.isSkipped ||
                    isDeleted ||
                    state.firstLearnedDate != nil ||
                    state.lastModifiedTime > 0
                guard shouldExport else { return nil }

                let rawId = wordMapById[state.wordId]?.rawId ?? String(state.wordId)
                return BackupWordProgress(
                    wordId: state.wordId,
                    srsLevel: state.repetitionCount,
                    stability: state.stability,
                    difficulty: state.difficulty,
                    interval: state.interval,
                    nextReviewDate: Int64(state.nextReviewDate),
                    isFavorite: state.isFavorite,
                    isSkipped: state.isSkipped,
                    isDeleted: isDeleted,
                    deletedTime: deletedMeta?.deletedTime ?? 0,
                    lastModifiedTime: state.lastModifiedTime,
                    lastReviewedDate: state.lastReviewedDate.map { Int64($0) },
                    firstLearnedDate: state.firstLearnedDate.map { Int64($0) },
                    type: state.type,
                    rawId: rawId
                )
            }

        // 2. 筛选并导出语法学习进度
        let exportedGrammars: [BackupGrammarProgress] = grammarStates.values
            .sorted { $0.grammarId < $1.grammarId }
            .compactMap { state in
                let deletedMeta = supplemental.grammarDeletedMeta[state.grammarId]
                let isDeleted = deletedMeta?.isDeleted ?? false
                let shouldExport = state.repetitionCount > 0 ||
                    state.isFavorite ||
                    state.isSkipped ||
                    isDeleted ||
                    state.firstLearnedDate != nil ||
                    state.lastModifiedTime > 0
                guard shouldExport else { return nil }

                let rawId = grammarMapById[state.grammarId]?.rawId ?? String(state.grammarId)
                return BackupGrammarProgress(
                    grammarId: state.grammarId,
                    srsLevel: state.repetitionCount,
                    stability: state.stability,
                    difficulty: state.difficulty,
                    interval: state.interval,
                    nextReviewDate: Int64(state.nextReviewDate),
                    isFavorite: state.isFavorite,
                    isSkipped: state.isSkipped,
                    isDeleted: isDeleted,
                    deletedTime: deletedMeta?.deletedTime ?? 0,
                    lastModifiedTime: state.lastModifiedTime,
                    lastReviewedDate: state.lastReviewedDate.map { Int64($0) },
                    firstLearnedDate: state.firstLearnedDate.map { Int64($0) },
                    type: state.type,
                    uuid: nil,
                    rawId: rawId
                )
            }

        // 3. 导出每日学习记录（按日期倒序对齐 Android Cursor）
        let exportedStudyRecords: [BackupStudyRecordItem] = dailyRecords.values
            .sorted { $0.date > $1.date }
            .map { record in
                let extra = supplemental.studyRecordExtras[Int64(record.date)]
                return BackupStudyRecordItem(
                    date: Int64(record.date),
                    learnedWords: record.learnedWords,
                    learnedGrammars: record.learnedGrammars,
                    reviewedWords: record.reviewedWords,
                    reviewedGrammars: record.reviewedGrammars,
                    skippedWords: extra?.skippedWords ?? 0,
                    skippedGrammars: extra?.skippedGrammars ?? 0,
                    testCount: extra?.testCount ?? 0,
                    timestamp: Int64(record.updatedAt.timeIntervalSince1970 * 1000)
                )
            }

        // 4. 计算连续打卡与学习天数
        let resetHour = await MainActor.run { [suite = defaultsSuiteName] in
            LearningPreferencesConfig.learningDayResetHour(from: resolveDefaults(suiteName: suite))
        }
        let today = LearningLocalStorage.getLearningDay(resetHour: resetHour)
        let calculatedStreak = (try? await learningStorage.calculateCurrentStreak(today: today)) ?? 0
        let activeDaysCount = dailyRecords.values.filter { $0.totalCount > 0 }.count
        let resolvedTotalStudyDays = max(activeDaysCount, supplemental.totalStudyDays ?? 0)
        let resolvedStreak = calculatedStreak > 0 ? calculatedStreak : (supplemental.studyStreak ?? 0)

        let exportSettings = await captureSettingsSnapshot(suiteName: defaultsSuiteName)
        let userData = BackupUserData(
            profile: BackupUserProfile(userId: userId, username: "User", email: ""),
            settings: exportSettings,
            wordProgress: exportedWords,
            grammarProgress: exportedGrammars,
            favoriteQuestions: supplemental.favoriteQuestions,
            wrongAnswers: BackupWrongAnswersData(
                words: supplemental.wordWrongAnswers,
                grammars: supplemental.grammarWrongAnswers
            ),
            testRecords: supplemental.testRecords,
            studyRecords: exportedStudyRecords,
            studyStreak: resolvedStreak,
            testStreak: supplemental.testStreak ?? 0,
            maxTestStreak: supplemental.maxTestStreak ?? 0,
            totalStudyDays: resolvedTotalStudyDays
        )

        return NemoExportData(
            exportInfo: BackupExportInfo(appName: "Nemo", version: 2, exportDate: Date().description),
            userData: userData
        )
    }

    // MARK: - 预览导入 (Dry-Run)

    /// 预览备份导入将产生的变更（不写入本地存储）
    public func previewImport(_ dataString: String, strategy: ImportStrategy) async throws -> ImportPreview {
        let exportData = try decodeExportData(from: dataString)
        let validationResult = try BackupValidator.validate(exportData)
        let userData = validationResult.data.userData
        let validationSummary = validationResult.toSummary()

        switch strategy {
        case .merge:
            return try await previewMerge(userData: userData, validationSummary: validationSummary)
        case .replace:
            return try await previewReplace(userData: userData, validationSummary: validationSummary)
        }
    }

    private let maxImportFileSizeBytes = 50 * 1024 * 1024

    // MARK: - 执行导入

    /// 从原始文件字节流导入备份数据（支持二进制 GZIP、Base64-GZIP 与明文 JSON）
    public func importData(fromFileData data: Data, strategy: ImportStrategy = .merge) async -> ImportResult {
        if data.count > maxImportFileSizeBytes {
            return ImportResult(
                success: false,
                message: "备份文件异常过大 (\(data.count / 1024 / 1024)MB)，已拒绝导入"
            )
        }

        do {
            let content: String
            if BackupCompression.isRawGzipBytes(data) {
                content = try BackupCompression.decompressGzipData(data)
            } else if let utf8String = String(data: data, encoding: .utf8) {
                content = utf8String
            } else {
                return ImportResult(success: false, message: "读取文件失败：不支持的文本编码")
            }
            return await importData(content, strategy: strategy)
        } catch let compressionError as BackupCompressionError {
            return ImportResult(success: false, message: "导入失败: \(compressionError.localizedDescription)")
        } catch {
            return ImportResult(success: false, message: "导入失败: \(error.localizedDescription)")
        }
    }

    /// 导入备份数据（自动识别压缩与明文 JSON）
    public func importData(_ dataString: String, strategy: ImportStrategy = .merge) async -> ImportResult {
        var oldSettingsSnapshot: BackupExportSettings? = nil
        do {
            let exportData = try decodeExportData(from: dataString)
            let validationResult = try BackupValidator.validate(exportData)
            let userData = validationResult.data.userData

            let stats: ImportStats
            switch strategy {
            case .merge:
                stats = try await importMerge(userData: userData)
            case .replace:
                stats = try await importReplace(userData: userData)
            }

            if let settings = userData.settings {
                oldSettingsSnapshot = await captureSettingsSnapshot(suiteName: defaultsSuiteName)
                await applySettings(settings, suiteName: defaultsSuiteName)
            }

            await MainActor.run {
                NotificationCenter.default.post(name: Notification.Name("NemoLearningSessionDidFinish"), object: nil)
                NotificationCenter.default.post(name: Notification.Name("NemoBackupDidRestore"), object: nil)
            }

            let validationSummary = validationResult.toSummary()
            let suffix = validationSummary.isEmpty ? "" : "\n校验提示: \(validationSummary)"
            let message = "导入成功！\n单词: 更新\(stats.wordUpdateCount) / 新增\(stats.wordInsertCount) / 跳过\(stats.wordSkipCount)\n语法: 更新\(stats.grammarUpdateCount) / 新增\(stats.grammarInsertCount) / 跳过\(stats.grammarSkipCount)\(suffix)"
            return ImportResult(success: true, message: message)
        } catch {
            if let rollbackSnapshot = oldSettingsSnapshot {
                await applySettings(rollbackSnapshot, suiteName: defaultsSuiteName)
            }
            let errorMessage: String
            if error is DecodingError {
                errorMessage = "文件格式异常，无法解析"
            } else if let validationError = error as? BackupValidationError {
                errorMessage = validationError.localizedDescription
            } else if let compressionError = error as? BackupCompressionError {
                errorMessage = "导入失败: \(compressionError.localizedDescription)"
            } else {
                errorMessage = "导入失败: \(error.localizedDescription)"
            }
            return ImportResult(success: false, message: errorMessage)
        }
    }

    // MARK: - 私有解析与预览

    private func decodeExportData(from dataString: String) throws -> NemoExportData {
        let jsonString: String
        if BackupCompression.isCompressed(dataString) {
            jsonString = try BackupCompression.decompress(dataString)
        } else {
            jsonString = dataString
        }

        guard let jsonData = jsonString.data(using: .utf8) else {
            throw BackupCompressionError.invalidUtf8Encoding
        }
        return try JSONDecoder().decode(NemoExportData.self, from: jsonData)
    }

    private func previewMerge(userData: BackupUserData, validationSummary: String) async throws -> ImportPreview {
        let allWords = try await dictionaryStorage.loadWords()
        let allGrammars = try await dictionaryStorage.loadGrammars()
        let localWordStates = try await learningStorage.getAllStudyStates()
        let localGrammarStates = try await learningStorage.getAllGrammarStudyStates()
        let localStudyRecords = try await learningStorage.getAllRecords()
        let supplemental = await supplementalStorage.loadSnapshot()

        let localWordByRawId = buildWordRawIdMap(allWords)
        let localGrammarByRawId = buildGrammarRawIdMap(allGrammars)

        var wordUpdate = 0
        var wordInsert = 0
        var wordSkip = 0
        for remote in userData.wordProgress {
            guard let targetLocalId = localWordByRawId[remote.rawId]?.id else {
                wordSkip += 1
                continue
            }
            if let local = localWordStates[targetLocalId] {
                if remote.lastModifiedTime > local.lastModifiedTime {
                    wordUpdate += 1
                } else {
                    wordSkip += 1
                }
            } else {
                wordInsert += 1
            }
        }

        var grammarUpdate = 0
        var grammarInsert = 0
        var grammarSkip = 0
        for remote in userData.grammarProgress {
            guard let targetLocalId = localGrammarByRawId[remote.rawId]?.id else {
                grammarSkip += 1
                continue
            }
            if let local = localGrammarStates[targetLocalId] {
                if remote.lastModifiedTime > local.lastModifiedTime {
                    grammarUpdate += 1
                } else {
                    grammarSkip += 1
                }
            } else {
                grammarInsert += 1
            }
        }

        let localWordWrongUuids = Set(supplemental.wordWrongAnswers.compactMap(\.uuid))
        let localGrammarWrongUuids = Set(supplemental.grammarWrongAnswers.compactMap(\.uuid))
        var wrongAnswerNew = 0
        for remote in userData.wrongAnswers.words {
            if localWordByRawId[remote.rawId] != nil,
               let uuid = remote.uuid,
               !localWordWrongUuids.contains(uuid) {
                wrongAnswerNew += 1
            } else if localWordByRawId[remote.rawId] != nil && remote.uuid == nil {
                wrongAnswerNew += 1
            }
        }
        for remote in userData.wrongAnswers.grammars {
            if localGrammarByRawId[remote.rawId] != nil,
               let uuid = remote.uuid,
               !localGrammarWrongUuids.contains(uuid) {
                wrongAnswerNew += 1
            } else if localGrammarByRawId[remote.rawId] != nil && remote.uuid == nil {
                wrongAnswerNew += 1
            }
        }

        let localTestUuids = Set(supplemental.testRecords.compactMap(\.uuid))
        let testRecordNew = userData.testRecords.filter { item in
            guard let uuid = item.uuid else { return true }
            return !localTestUuids.contains(uuid)
        }.count

        let studyRecordNew = userData.studyRecords.filter { item in
            localStudyRecords[Int(item.date)] == nil
        }.count

        let localFavKeys = Set(supplemental.favoriteQuestions.map { $0.jsonId ?? String($0.id) })
        let favoriteNew = userData.favoriteQuestions.filter { item in
            !localFavKeys.contains(item.jsonId ?? String(item.id))
        }.count

        return ImportPreview(
            strategy: .merge,
            wordUpdateCount: wordUpdate,
            wordInsertCount: wordInsert,
            wordSkipCount: wordSkip,
            grammarUpdateCount: grammarUpdate,
            grammarInsertCount: grammarInsert,
            grammarSkipCount: grammarSkip,
            wrongAnswerNewCount: wrongAnswerNew,
            testRecordNewCount: testRecordNew,
            studyRecordNewCount: studyRecordNew,
            favoriteNewCount: favoriteNew,
            settingsWillChange: userData.settings != nil,
            validationSummary: validationSummary
        )
    }

    private func previewReplace(userData: BackupUserData, validationSummary: String) async throws -> ImportPreview {
        let localWordStates = try await learningStorage.getAllStudyStates()
        let localGrammarStates = try await learningStorage.getAllGrammarStudyStates()

        return ImportPreview(
            strategy: .replace,
            wordInsertCount: userData.wordProgress.count,
            grammarInsertCount: userData.grammarProgress.count,
            wrongAnswerNewCount: userData.wrongAnswers.words.count + userData.wrongAnswers.grammars.count,
            testRecordNewCount: userData.testRecords.count,
            studyRecordNewCount: userData.studyRecords.count,
            favoriteNewCount: userData.favoriteQuestions.count,
            localWordStateCount: localWordStates.count,
            localGrammarStateCount: localGrammarStates.count,
            settingsWillChange: userData.settings != nil,
            validationSummary: validationSummary
        )
    }

    // MARK: - 私有合并与覆盖执行

    private func importMerge(userData: BackupUserData) async throws -> ImportStats {
        let allWords = try await dictionaryStorage.loadWords()
        let allGrammars = try await dictionaryStorage.loadGrammars()
        let localWordByRawId = buildWordRawIdMap(allWords)
        let localGrammarByRawId = buildGrammarRawIdMap(allGrammars)

        let localWordStates = try await learningStorage.getAllStudyStates()
        let localGrammarStates = try await learningStorage.getAllGrammarStudyStates()
        let localStudyRecords = try await learningStorage.getAllRecords()
        var supplemental = await supplementalStorage.loadSnapshot()

        var wordUpdateCount = 0
        var wordInsertCount = 0
        var wordSkipCount = 0
        var mergedWords: [WordStudyState] = []

        for remoteWord in userData.wordProgress {
            guard let targetLocalId = localWordByRawId[remoteWord.rawId]?.id else {
                wordSkipCount += 1
                continue
            }

            if let localState = localWordStates[targetLocalId] {
                if remoteWord.lastModifiedTime > localState.lastModifiedTime {
                    wordUpdateCount += 1
                    mergedWords.append(makeWordState(localId: targetLocalId, from: remoteWord, existingBuriedUntil: localState.buriedUntilDay, existingLapseCount: localState.lapseCount))
                    supplemental.wordDeletedMeta[targetLocalId] = BackupDeletedMeta(isDeleted: remoteWord.isDeleted, deletedTime: remoteWord.deletedTime)
                } else {
                    wordSkipCount += 1
                }
            } else {
                wordInsertCount += 1
                mergedWords.append(makeWordState(localId: targetLocalId, from: remoteWord))
                supplemental.wordDeletedMeta[targetLocalId] = BackupDeletedMeta(isDeleted: remoteWord.isDeleted, deletedTime: remoteWord.deletedTime)
            }
        }

        var grammarUpdateCount = 0
        var grammarInsertCount = 0
        var grammarSkipCount = 0
        var grammarIdRedirectMap: [Int: Int] = [:]
        var mergedGrammars: [GrammarStudyState] = []

        for remoteGrammar in userData.grammarProgress {
            guard let targetLocalId = localGrammarByRawId[remoteGrammar.rawId]?.id else {
                grammarSkipCount += 1
                continue
            }
            grammarIdRedirectMap[remoteGrammar.grammarId] = targetLocalId

            if let localState = localGrammarStates[targetLocalId] {
                if remoteGrammar.lastModifiedTime > localState.lastModifiedTime {
                    grammarUpdateCount += 1
                    mergedGrammars.append(makeGrammarState(localId: targetLocalId, from: remoteGrammar, existingBuriedUntil: localState.buriedUntilDay, existingLapseCount: localState.lapseCount))
                    supplemental.grammarDeletedMeta[targetLocalId] = BackupDeletedMeta(isDeleted: remoteGrammar.isDeleted, deletedTime: remoteGrammar.deletedTime)
                } else {
                    grammarSkipCount += 1
                }
            } else {
                grammarInsertCount += 1
                mergedGrammars.append(makeGrammarState(localId: targetLocalId, from: remoteGrammar))
                supplemental.grammarDeletedMeta[targetLocalId] = BackupDeletedMeta(isDeleted: remoteGrammar.isDeleted, deletedTime: remoteGrammar.deletedTime)
            }
        }

        // 合并学习记录
        var mergedRecords: [StudyDailyRecord] = []
        for remote in userData.studyRecords {
            let day = Int(remote.date)
            if let local = localStudyRecords[day] {
                let localTs = Int64(local.updatedAt.timeIntervalSince1970 * 1000)
                if remote.timestamp > localTs {
                    mergedRecords.append(
                        StudyDailyRecord(
                            date: day,
                            learnedWords: max(local.learnedWords, remote.learnedWords),
                            reviewedWords: max(local.reviewedWords, remote.reviewedWords),
                            learnedGrammars: max(local.learnedGrammars, remote.learnedGrammars),
                            reviewedGrammars: max(local.reviewedGrammars, remote.reviewedGrammars),
                            updatedAt: Date(timeIntervalSince1970: Double(remote.timestamp) / 1000.0)
                        )
                    )
                    let existingExtra = supplemental.studyRecordExtras[remote.date] ?? BackupStudyRecordExtra()
                    supplemental.studyRecordExtras[remote.date] = BackupStudyRecordExtra(
                        skippedWords: max(existingExtra.skippedWords, remote.skippedWords),
                        skippedGrammars: max(existingExtra.skippedGrammars, remote.skippedGrammars),
                        testCount: max(existingExtra.testCount, remote.testCount)
                    )
                }
            } else {
                mergedRecords.append(
                    StudyDailyRecord(
                        date: day,
                        learnedWords: remote.learnedWords,
                        reviewedWords: remote.reviewedWords,
                        learnedGrammars: remote.learnedGrammars,
                        reviewedGrammars: remote.reviewedGrammars,
                        updatedAt: Date(timeIntervalSince1970: Double(remote.timestamp) / 1000.0)
                    )
                )
                supplemental.studyRecordExtras[remote.date] = BackupStudyRecordExtra(
                    skippedWords: remote.skippedWords,
                    skippedGrammars: remote.skippedGrammars,
                    testCount: remote.testCount
                )
            }
        }

        // 合并补充数据：单词错题、语法错题、收藏题目、测验记录
        supplemental.wordWrongAnswers = mergeWordWrongAnswers(
            existing: supplemental.wordWrongAnswers,
            incoming: userData.wrongAnswers.words,
            localWordByRawId: localWordByRawId
        )
        supplemental.grammarWrongAnswers = mergeGrammarWrongAnswers(
            existing: supplemental.grammarWrongAnswers,
            incoming: userData.wrongAnswers.grammars,
            localGrammarByRawId: localGrammarByRawId
        )
        supplemental.favoriteQuestions = mergeFavorites(
            existing: supplemental.favoriteQuestions,
            incoming: userData.favoriteQuestions,
            grammarIdRedirectMap: grammarIdRedirectMap
        )
        supplemental.testRecords = mergeTestRecords(
            existing: supplemental.testRecords,
            incoming: userData.testRecords
        )

        if let totalStudyDays = userData.totalStudyDays {
            supplemental.totalStudyDays = totalStudyDays
            supplemental.studyStreak = userData.studyStreak ?? 0
            supplemental.maxTestStreak = userData.maxTestStreak ?? 0
            supplemental.testStreak = userData.testStreak ?? 0
        }

        try await learningStorage.mergeStudyData(
            wordStates: mergedWords,
            grammarStates: mergedGrammars,
            records: mergedRecords
        )
        try await supplementalStorage.saveSnapshot(supplemental)

        return ImportStats(
            wordUpdateCount: wordUpdateCount,
            wordInsertCount: wordInsertCount,
            wordSkipCount: wordSkipCount,
            grammarUpdateCount: grammarUpdateCount,
            grammarInsertCount: grammarInsertCount,
            grammarSkipCount: grammarSkipCount
        )
    }

    private func importReplace(userData: BackupUserData) async throws -> ImportStats {
        let allWords = try await dictionaryStorage.loadWords()
        let allGrammars = try await dictionaryStorage.loadGrammars()
        let localWordByRawId = buildWordRawIdMap(allWords)
        let localGrammarByRawId = buildGrammarRawIdMap(allGrammars)

        var wordInsertCount = 0
        var wordSkipCount = 0
        var replacedWords: [WordStudyState] = []
        var wordDeletedMeta: [Int: BackupDeletedMeta] = [:]

        for remoteWord in userData.wordProgress {
            guard let targetLocalId = localWordByRawId[remoteWord.rawId]?.id else {
                wordSkipCount += 1
                continue
            }
            wordInsertCount += 1
            replacedWords.append(makeWordState(localId: targetLocalId, from: remoteWord))
            wordDeletedMeta[targetLocalId] = BackupDeletedMeta(isDeleted: remoteWord.isDeleted, deletedTime: remoteWord.deletedTime)
        }

        var grammarInsertCount = 0
        var grammarSkipCount = 0
        var grammarIdRedirectMap: [Int: Int] = [:]
        var replacedGrammars: [GrammarStudyState] = []
        var grammarDeletedMeta: [Int: BackupDeletedMeta] = [:]

        for remoteGrammar in userData.grammarProgress {
            guard let targetLocalId = localGrammarByRawId[remoteGrammar.rawId]?.id else {
                grammarSkipCount += 1
                continue
            }
            grammarIdRedirectMap[remoteGrammar.grammarId] = targetLocalId
            grammarInsertCount += 1
            replacedGrammars.append(makeGrammarState(localId: targetLocalId, from: remoteGrammar))
            grammarDeletedMeta[targetLocalId] = BackupDeletedMeta(isDeleted: remoteGrammar.isDeleted, deletedTime: remoteGrammar.deletedTime)
        }

        var replacedRecords: [StudyDailyRecord] = []
        var studyRecordExtras: [Int64: BackupStudyRecordExtra] = [:]
        for remote in userData.studyRecords {
            replacedRecords.append(
                StudyDailyRecord(
                    date: Int(remote.date),
                    learnedWords: remote.learnedWords,
                    reviewedWords: remote.reviewedWords,
                    learnedGrammars: remote.learnedGrammars,
                    reviewedGrammars: remote.reviewedGrammars,
                    updatedAt: Date(timeIntervalSince1970: Double(remote.timestamp) / 1000.0)
                )
            )
            studyRecordExtras[remote.date] = BackupStudyRecordExtra(
                skippedWords: remote.skippedWords,
                skippedGrammars: remote.skippedGrammars,
                testCount: remote.testCount
            )
        }

        let replacedWordWrongs: [BackupWrongAnswerItem] = userData.wrongAnswers.words.compactMap { remote in
            guard let localId = localWordByRawId[remote.rawId]?.id else { return nil }
            return BackupWrongAnswerItem(
                wordId: localId,
                timestamp: remote.timestamp,
                testMode: remote.testMode ?? "",
                userAnswer: remote.userAnswer ?? "",
                correctAnswer: remote.correctAnswer ?? "",
                uuid: remote.uuid ?? UUID().uuidString,
                isDeleted: remote.isDeleted,
                deletedTime: remote.deletedTime,
                lastModifiedTime: remote.lastModifiedTime,
                rawId: remote.rawId
            )
        }

        let replacedGrammarWrongs: [BackupGrammarWrongAnswerItem] = userData.wrongAnswers.grammars.compactMap { remote in
            guard let localId = localGrammarByRawId[remote.rawId]?.id else { return nil }
            return BackupGrammarWrongAnswerItem(
                grammarId: localId,
                timestamp: remote.timestamp,
                testMode: remote.testMode ?? "",
                userAnswer: remote.userAnswer ?? "",
                correctAnswer: remote.correctAnswer ?? "",
                uuid: remote.uuid ?? UUID().uuidString,
                isDeleted: remote.isDeleted,
                deletedTime: remote.deletedTime,
                lastModifiedTime: remote.lastModifiedTime,
                rawId: remote.rawId
            )
        }

        let replacedFavorites: [BackupFavoriteQuestionItem] = userData.favoriteQuestions.map { remote in
            BackupFavoriteQuestionItem(
                id: remote.id,
                grammarId: remote.grammarId.map { grammarIdRedirectMap[$0] ?? $0 },
                jsonId: remote.jsonId,
                questionType: remote.questionType,
                questionText: remote.questionText,
                optionsJson: remote.optionsJson,
                correctAnswer: remote.correctAnswer,
                explanation: remote.explanation,
                timestamp: remote.timestamp
            )
        }

        let replacedTests: [BackupTestRecordItem] = userData.testRecords.map { remote in
            BackupTestRecordItem(
                date: remote.date,
                totalQuestions: remote.totalQuestions,
                correctAnswers: remote.correctAnswers,
                testMode: remote.testMode,
                timestamp: remote.timestamp,
                uuid: remote.uuid ?? UUID().uuidString,
                isDeleted: remote.isDeleted,
                deletedTime: remote.deletedTime,
                lastModifiedTime: remote.lastModifiedTime
            )
        }

        let newSupplemental = BackupSupplementalSnapshot(
            wordWrongAnswers: replacedWordWrongs,
            grammarWrongAnswers: replacedGrammarWrongs,
            testRecords: replacedTests,
            favoriteQuestions: replacedFavorites,
            studyRecordExtras: studyRecordExtras,
            wordDeletedMeta: wordDeletedMeta,
            grammarDeletedMeta: grammarDeletedMeta,
            totalStudyDays: userData.totalStudyDays,
            studyStreak: userData.studyStreak,
            testStreak: userData.testStreak,
            maxTestStreak: userData.maxTestStreak
        )

        try await learningStorage.replaceAllStudyData(
            wordStates: replacedWords,
            grammarStates: replacedGrammars,
            records: replacedRecords
        )
        try await supplementalStorage.saveSnapshot(newSupplemental)

        return ImportStats(
            wordUpdateCount: 0,
            wordInsertCount: wordInsertCount,
            wordSkipCount: wordSkipCount,
            grammarUpdateCount: 0,
            grammarInsertCount: grammarInsertCount,
            grammarSkipCount: grammarSkipCount
        )
    }

    // MARK: - 设置快照与恢复

    @MainActor
    private func captureSettingsSnapshot(suiteName: String?) -> BackupExportSettings {
        let defaults = resolveDefaults(suiteName: suiteName)
        let alg = MemoryAlgorithmConfig.load(from: defaults)
        let dailyGoal = LearningPreferencesConfig.dailyWordGoal(from: defaults)
        let grammarDailyGoal = LearningPreferencesConfig.dailyGrammarGoal(from: defaults)
        let resetHour = LearningPreferencesConfig.learningDayResetHour(from: defaults)
        let isRandom = LearningPreferencesConfig.isRandomNewContentEnabled(from: defaults)

        let wordLevels = Set(defaults.stringArray(forKey: ExtraSettingsKeys.testSelectedWordLevels) ?? ["N5", "N4", "N3", "N2", "N1"])
        let grammarLevels = Set(defaults.stringArray(forKey: ExtraSettingsKeys.testSelectedGrammarLevels) ?? ["N5", "N4", "N3", "N2", "N1"])

        return BackupExportSettings(
            dailyGoal: dailyGoal,
            grammarDailyGoal: grammarDailyGoal,
            learningDayResetHour: resetHour,
            testQuestionCount: defaults.object(forKey: ExtraSettingsKeys.testQuestionCount) != nil
                ? defaults.integer(forKey: ExtraSettingsKeys.testQuestionCount) : 10,
            testTimeLimitMinutes: defaults.object(forKey: ExtraSettingsKeys.testTimeLimitMinutes) != nil
                ? defaults.integer(forKey: ExtraSettingsKeys.testTimeLimitMinutes) : 10,
            testShuffleQuestions: defaults.object(forKey: ExtraSettingsKeys.testShuffleQuestions) != nil
                ? defaults.bool(forKey: ExtraSettingsKeys.testShuffleQuestions) : true,
            testShuffleOptions: defaults.object(forKey: ExtraSettingsKeys.testShuffleOptions) != nil
                ? defaults.bool(forKey: ExtraSettingsKeys.testShuffleOptions) : true,
            testAutoAdvance: defaults.object(forKey: ExtraSettingsKeys.testAutoAdvance) != nil
                ? defaults.bool(forKey: ExtraSettingsKeys.testAutoAdvance) : true,
            testPrioritizeWrong: defaults.bool(forKey: ExtraSettingsKeys.testPrioritizeWrong),
            testPrioritizeNew: defaults.bool(forKey: ExtraSettingsKeys.testPrioritizeNew),
            testQuestionSource: defaults.string(forKey: ExtraSettingsKeys.testQuestionSource) ?? "today",
            testWrongAnswerRemovalThreshold: defaults.integer(forKey: ExtraSettingsKeys.testWrongAnswerRemovalThreshold),
            testContentType: defaults.string(forKey: ExtraSettingsKeys.testContentType) ?? "mixed",
            testSelectedWordLevels: wordLevels,
            testSelectedGrammarLevels: grammarLevels,
            learningSteps: alg.learningSteps,
            learnAheadLimit: alg.learnAheadLimitMinutes,
            relearningSteps: alg.relearningSteps,
            isRandomNewContentEnabled: isRandom,
            targetRetention: alg.targetRetention,
            aiWorkshopDifficulty: defaults.string(forKey: ExtraSettingsKeys.aiWorkshopDifficulty) ?? "N5",
            aiReadingTheme: defaults.string(forKey: ExtraSettingsKeys.aiReadingTheme) ?? "日常生活",
            aiReadingDifficulty: defaults.string(forKey: ExtraSettingsKeys.aiReadingDifficulty) ?? "N5"
        )
    }

    @MainActor
    private func applySettings(_ settings: BackupExportSettings, suiteName: String?) {
        let defaults = resolveDefaults(suiteName: suiteName)
        defaults.set(settings.dailyGoal, forKey: LearningPreferencesConfig.Keys.dailyWordGoal)
        defaults.set(settings.grammarDailyGoal, forKey: LearningPreferencesConfig.Keys.dailyGrammarGoal)
        defaults.set(settings.learningDayResetHour, forKey: LearningPreferencesConfig.Keys.learningDayResetHour)
        defaults.set(settings.isRandomNewContentEnabled, forKey: LearningPreferencesConfig.Keys.isRandomNewContentEnabled)

        var alg = MemoryAlgorithmConfig.load(from: defaults)
        alg.learningSteps = settings.learningSteps
        alg.relearningSteps = settings.relearningSteps
        alg.learnAheadLimitMinutes = settings.learnAheadLimit
        alg.targetRetention = settings.targetRetention
        MemoryAlgorithmConfig.save(alg, to: defaults)

        defaults.set(settings.testQuestionCount, forKey: ExtraSettingsKeys.testQuestionCount)
        defaults.set(settings.testTimeLimitMinutes, forKey: ExtraSettingsKeys.testTimeLimitMinutes)
        defaults.set(settings.testShuffleQuestions, forKey: ExtraSettingsKeys.testShuffleQuestions)
        defaults.set(settings.testShuffleOptions, forKey: ExtraSettingsKeys.testShuffleOptions)
        defaults.set(settings.testAutoAdvance, forKey: ExtraSettingsKeys.testAutoAdvance)
        defaults.set(settings.testPrioritizeWrong, forKey: ExtraSettingsKeys.testPrioritizeWrong)
        defaults.set(settings.testPrioritizeNew, forKey: ExtraSettingsKeys.testPrioritizeNew)
        defaults.set(settings.testQuestionSource, forKey: ExtraSettingsKeys.testQuestionSource)
        defaults.set(settings.testWrongAnswerRemovalThreshold, forKey: ExtraSettingsKeys.testWrongAnswerRemovalThreshold)
        defaults.set(settings.testContentType, forKey: ExtraSettingsKeys.testContentType)
        defaults.set(Array(settings.testSelectedWordLevels).sorted(), forKey: ExtraSettingsKeys.testSelectedWordLevels)
        defaults.set(Array(settings.testSelectedGrammarLevels).sorted(), forKey: ExtraSettingsKeys.testSelectedGrammarLevels)
        defaults.set(settings.aiWorkshopDifficulty, forKey: ExtraSettingsKeys.aiWorkshopDifficulty)
        defaults.set(settings.aiReadingTheme, forKey: ExtraSettingsKeys.aiReadingTheme)
        defaults.set(settings.aiReadingDifficulty, forKey: ExtraSettingsKeys.aiReadingDifficulty)
    }

    // MARK: - 映射辅助方法

    private func buildWordRawIdMap(_ words: [Word]) -> [String: Word] {
        var map: [String: Word] = [:]
        map.reserveCapacity(words.count)
        for word in words {
            let key = word.rawId ?? String(word.id)
            if map[key] == nil {
                map[key] = word
            }
        }
        return map
    }

    private func buildGrammarRawIdMap(_ grammars: [Grammar]) -> [String: Grammar] {
        var map: [String: Grammar] = [:]
        map.reserveCapacity(grammars.count)
        for grammar in grammars {
            let key = grammar.rawId ?? String(grammar.id)
            if map[key] == nil {
                map[key] = grammar
            }
        }
        return map
    }

    private func makeWordState(
        localId: Int,
        from remote: BackupWordProgress,
        existingBuriedUntil: Int = 0,
        existingLapseCount: Int = 0
    ) -> WordStudyState {
        let inferredType: Int
        if remote.type != 0 {
            inferredType = remote.type
        } else if remote.srsLevel > 0 || remote.nextReviewDate > 0 {
            inferredType = 2
        } else {
            inferredType = 0
        }

        return WordStudyState(
            wordId: localId,
            repetitionCount: remote.srsLevel,
            stability: remote.stability,
            difficulty: remote.difficulty,
            interval: remote.interval,
            nextReviewDate: Int(remote.nextReviewDate),
            lastReviewedDate: remote.lastReviewedDate.map { Int($0) },
            firstLearnedDate: remote.firstLearnedDate.map { Int($0) },
            type: inferredType,
            isFavorite: remote.isFavorite,
            isSkipped: remote.isSkipped,
            buriedUntilDay: existingBuriedUntil,
            lapseCount: existingLapseCount,
            lastModifiedTime: remote.lastModifiedTime
        )
    }

    private func makeGrammarState(
        localId: Int,
        from remote: BackupGrammarProgress,
        existingBuriedUntil: Int = 0,
        existingLapseCount: Int = 0
    ) -> GrammarStudyState {
        let inferredType: Int
        if remote.type != 0 {
            inferredType = remote.type
        } else if remote.srsLevel > 0 || remote.nextReviewDate > 0 {
            inferredType = 2
        } else {
            inferredType = 0
        }

        return GrammarStudyState(
            grammarId: localId,
            repetitionCount: remote.srsLevel,
            stability: remote.stability,
            difficulty: remote.difficulty,
            interval: remote.interval,
            nextReviewDate: Int(remote.nextReviewDate),
            lastReviewedDate: remote.lastReviewedDate.map { Int($0) },
            firstLearnedDate: remote.firstLearnedDate.map { Int($0) },
            type: inferredType,
            isFavorite: remote.isFavorite,
            isSkipped: remote.isSkipped,
            buriedUntilDay: existingBuriedUntil,
            lapseCount: existingLapseCount,
            lastModifiedTime: remote.lastModifiedTime
        )
    }

    private func mergeWordWrongAnswers(
        existing: [BackupWrongAnswerItem],
        incoming: [BackupWrongAnswerItem],
        localWordByRawId: [String: Word]
    ) -> [BackupWrongAnswerItem] {
        var result = existing
        var indexByUuid: [String: Int] = [:]
        for (idx, item) in result.enumerated() {
            if let uuid = item.uuid {
                indexByUuid[uuid] = idx
            }
        }

        for remote in incoming {
            guard let targetLocalId = localWordByRawId[remote.rawId]?.id else { continue }
            let uuid = remote.uuid ?? UUID().uuidString
            if let idx = remote.uuid.flatMap({ indexByUuid[$0] }) {
                let local = result[idx]
                if remote.timestamp > local.timestamp {
                    result[idx] = BackupWrongAnswerItem(
                        wordId: targetLocalId,
                        timestamp: remote.timestamp,
                        testMode: remote.testMode ?? local.testMode,
                        userAnswer: remote.userAnswer ?? local.userAnswer,
                        correctAnswer: remote.correctAnswer ?? local.correctAnswer,
                        uuid: uuid,
                        isDeleted: remote.isDeleted,
                        deletedTime: remote.deletedTime,
                        lastModifiedTime: remote.lastModifiedTime,
                        rawId: remote.rawId
                    )
                }
            } else {
                indexByUuid[uuid] = result.count
                result.append(
                    BackupWrongAnswerItem(
                        wordId: targetLocalId,
                        timestamp: remote.timestamp,
                        testMode: remote.testMode ?? "",
                        userAnswer: remote.userAnswer ?? "",
                        correctAnswer: remote.correctAnswer ?? "",
                        uuid: uuid,
                        isDeleted: remote.isDeleted,
                        deletedTime: remote.deletedTime,
                        lastModifiedTime: remote.lastModifiedTime,
                        rawId: remote.rawId
                    )
                )
            }
        }
        return result
    }

    private func mergeGrammarWrongAnswers(
        existing: [BackupGrammarWrongAnswerItem],
        incoming: [BackupGrammarWrongAnswerItem],
        localGrammarByRawId: [String: Grammar]
    ) -> [BackupGrammarWrongAnswerItem] {
        var result = existing
        var indexByUuid: [String: Int] = [:]
        for (idx, item) in result.enumerated() {
            if let uuid = item.uuid {
                indexByUuid[uuid] = idx
            }
        }

        for remote in incoming {
            guard let targetLocalId = localGrammarByRawId[remote.rawId]?.id else { continue }
            let uuid = remote.uuid ?? UUID().uuidString
            if let idx = remote.uuid.flatMap({ indexByUuid[$0] }) {
                let local = result[idx]
                if remote.timestamp > local.timestamp {
                    result[idx] = BackupGrammarWrongAnswerItem(
                        grammarId: targetLocalId,
                        timestamp: remote.timestamp,
                        testMode: remote.testMode ?? local.testMode,
                        userAnswer: remote.userAnswer ?? local.userAnswer,
                        correctAnswer: remote.correctAnswer ?? local.correctAnswer,
                        uuid: uuid,
                        isDeleted: remote.isDeleted,
                        deletedTime: remote.deletedTime,
                        lastModifiedTime: remote.lastModifiedTime,
                        rawId: remote.rawId
                    )
                }
            } else {
                indexByUuid[uuid] = result.count
                result.append(
                    BackupGrammarWrongAnswerItem(
                        grammarId: targetLocalId,
                        timestamp: remote.timestamp,
                        testMode: remote.testMode ?? "",
                        userAnswer: remote.userAnswer ?? "",
                        correctAnswer: remote.correctAnswer ?? "",
                        uuid: uuid,
                        isDeleted: remote.isDeleted,
                        deletedTime: remote.deletedTime,
                        lastModifiedTime: remote.lastModifiedTime,
                        rawId: remote.rawId
                    )
                )
            }
        }
        return result
    }

    private func mergeFavorites(
        existing: [BackupFavoriteQuestionItem],
        incoming: [BackupFavoriteQuestionItem],
        grammarIdRedirectMap: [Int: Int]
    ) -> [BackupFavoriteQuestionItem] {
        var result = existing
        var existingKeys = Set(result.map { $0.jsonId ?? String($0.id) })

        for remote in incoming {
            let key = remote.jsonId ?? String(remote.id)
            guard !existingKeys.contains(key) else { continue }
            existingKeys.insert(key)
            result.append(
                BackupFavoriteQuestionItem(
                    id: remote.id,
                    grammarId: remote.grammarId.map { grammarIdRedirectMap[$0] ?? $0 },
                    jsonId: remote.jsonId,
                    questionType: remote.questionType,
                    questionText: remote.questionText,
                    optionsJson: remote.optionsJson,
                    correctAnswer: remote.correctAnswer,
                    explanation: remote.explanation,
                    timestamp: remote.timestamp
                )
            )
        }
        return result
    }

    private func mergeTestRecords(
        existing: [BackupTestRecordItem],
        incoming: [BackupTestRecordItem]
    ) -> [BackupTestRecordItem] {
        var result = existing
        var indexByUuid: [String: Int] = [:]
        for (idx, item) in result.enumerated() {
            if let uuid = item.uuid {
                indexByUuid[uuid] = idx
            }
        }

        for remote in incoming {
            let uuid = remote.uuid ?? UUID().uuidString
            if let idx = remote.uuid.flatMap({ indexByUuid[$0] }) {
                let local = result[idx]
                if remote.timestamp > local.timestamp {
                    result[idx] = BackupTestRecordItem(
                        date: remote.date,
                        totalQuestions: remote.totalQuestions,
                        correctAnswers: remote.correctAnswers,
                        testMode: remote.testMode,
                        timestamp: remote.timestamp,
                        uuid: uuid,
                        isDeleted: remote.isDeleted,
                        deletedTime: remote.deletedTime,
                        lastModifiedTime: remote.lastModifiedTime
                    )
                }
            } else {
                indexByUuid[uuid] = result.count
                result.append(
                    BackupTestRecordItem(
                        date: remote.date,
                        totalQuestions: remote.totalQuestions,
                        correctAnswers: remote.correctAnswers,
                        testMode: remote.testMode,
                        timestamp: remote.timestamp,
                        uuid: uuid,
                        isDeleted: remote.isDeleted,
                        deletedTime: remote.deletedTime,
                        lastModifiedTime: remote.lastModifiedTime
                    )
                )
            }
        }
        return result
    }
}
