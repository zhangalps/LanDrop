#include "core/DeviceDiscovery.h"
#include "core/PacketCodec.h"
#include "core/remote/RemoteDesktopController.h"
#include "core/remote/RemoteProtocol.h"
#include "core/Protocol.h"
#include "core/session/GroupManager.h"
#include "core/session/TransferManager.h"
#include "platform/AiAssistantController.h"
#include "platform/AndroidHelper.h"
#include "platform/ClipboardBridge.h"
#include "platform/WindowsScreenCapture.h"
#include "platform/WindowsScreenRecorder.h"

#include <QColor>
#include <QCryptographicHash>
#include <QFile>
#include <QFont>
#include <QImage>
#include <QPainter>
#include <QRandomGenerator>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QtEndian>

using namespace landrop;

namespace {

QByteArray sha256OfFile(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) {
        return {};
    }
    QCryptographicHash hash(QCryptographicHash::Sha256);
    hash.addData(&f);
    return hash.result();
}

} // namespace

class LanDropTests : public QObject
{
    Q_OBJECT

private slots:
    void testCodecHeaderFormatAndSinglePacket()
    {
        const QByteArray payload = QByteArrayLiteral("hello landrop");
        const QByteArray frame = PacketCodec::encode(MsgType::TextMessage, payload);

        QCOMPARE(frame.size(), kHeaderSize + payload.size());
        QCOMPARE(qFromBigEndian<quint32>(frame.constData()), kProtocolMagic);
        QCOMPARE(static_cast<quint8>(frame.at(4)), static_cast<quint8>(MsgType::TextMessage));
        QCOMPARE(qFromBigEndian<quint64>(frame.constData() + 5), static_cast<quint64>(payload.size()));

        PacketCodec codec;
        QList<QPair<MsgType, QByteArray>> received;
        connect(&codec, &PacketCodec::packetReceived, this, [&](MsgType t, const QByteArray &p) {
            received.append({t, p});
        });

        codec.feed(frame);
        QCOMPARE(received.size(), 1);
        QCOMPARE(received.at(0).first, MsgType::TextMessage);
        QCOMPARE(received.at(0).second, payload);
    }

    void testCodecStickyAndByteByByteFragmentation()
    {
        const QByteArray f1 = PacketCodec::encode(MsgType::HandshakeReq, QByteArrayLiteral("{\"a\":1}"));
        const QByteArray f2 = PacketCodec::encode(MsgType::TextMessage, QByteArrayLiteral("{\"b\":2}"));
        const QByteArray f3 = PacketCodec::encode(MsgType::Heartbeat, QByteArray());

        const QByteArray combined = f1 + f2 + f3;

        // 1) All concatenated in one feed (sticky packets)
        {
            PacketCodec codec;
            QList<QPair<MsgType, QByteArray>> received;
            connect(&codec, &PacketCodec::packetReceived, this, [&](MsgType t, const QByteArray &p) {
                received.append({t, p});
            });
            codec.feed(combined);
            QCOMPARE(received.size(), 3);
            QCOMPARE(received.at(0).first, MsgType::HandshakeReq);
            QCOMPARE(received.at(1).first, MsgType::TextMessage);
            QCOMPARE(received.at(2).first, MsgType::Heartbeat);
            QVERIFY(received.at(2).second.isEmpty());
        }

        // 2) Byte-by-byte fragmentation
        {
            PacketCodec codec;
            QList<QPair<MsgType, QByteArray>> received;
            connect(&codec, &PacketCodec::packetReceived, this, [&](MsgType t, const QByteArray &p) {
                received.append({t, p});
            });
            for (int i = 0; i < combined.size(); ++i) {
                codec.feed(combined.mid(i, 1));
            }
            QCOMPARE(received.size(), 3);
            QCOMPARE(received.at(0).second, QByteArrayLiteral("{\"a\":1}"));
            QCOMPARE(received.at(1).second, QByteArrayLiteral("{\"b\":2}"));
            QCOMPARE(received.at(2).second, QByteArray());
        }
    }

    void testCodecInvalidMagicAndOversizedPayload()
    {
        {
            PacketCodec codec;
            QSignalSpy errSpy(&codec, &PacketCodec::protocolError);
            QByteArray bad(kHeaderSize, '\0');
            qToBigEndian<quint32>(0x12345678U, bad.data());
            codec.feed(bad);
            QCOMPARE(errSpy.count(), 1);
        }

        {
            PacketCodec codec;
            QSignalSpy errSpy(&codec, &PacketCodec::protocolError);
            QByteArray huge(kHeaderSize, '\0');
            qToBigEndian<quint32>(kProtocolMagic, huge.data());
            huge[4] = static_cast<char>(MsgType::FileChunk);
            qToBigEndian<quint64>(kMaxFramePayload + 1, huge.data() + 5);
            codec.feed(huge);
            QCOMPARE(errSpy.count(), 1);
        }
    }

    void testHandshakeReject()
    {
        TransferManager alice(QStringLiteral("id-alice"), QStringLiteral("Alice"), QStringLiteral("windows"));
        TransferManager bob(QStringLiteral("id-bob"), QStringLiteral("Bob"), QStringLiteral("android"));
        QVERIFY(alice.startServer(0));
        QVERIFY(bob.startServer(0));

        QSignalSpy incomingSpy(&bob, &TransferManager::incomingRequestChanged);
        QSignalSpy rejectSpy(&alice, &TransferManager::handshakeRejected);

        alice.connectToDevice(QStringLiteral("id-bob"), QStringLiteral("Bob"), QStringLiteral("android"),
                              QStringLiteral("127.0.0.1"), bob.serverPort());

        QTRY_VERIFY_WITH_TIMEOUT(bob.hasIncomingRequest(), 3000);
        QCOMPARE(bob.incomingPeerId(), QStringLiteral("id-alice"));

        bob.rejectIncomingRequest(QStringLiteral("id-alice"));
        QTRY_COMPARE_WITH_TIMEOUT(rejectSpy.count(), 1, 3000);
        QCOMPARE(alice.activePeerState(), static_cast<int>(SessionState::Disconnected));
    }

    void testEndToEndTextAndStreamingLargeFile()
    {
        QTemporaryDir tempDir;
        QVERIFY(tempDir.isValid());

        // Generate a 10 MB random file
        const QString sourcePath = tempDir.filePath(QStringLiteral("sample_10mb.bin"));
        {
            QFile src(sourcePath);
            QVERIFY(src.open(QIODevice::WriteOnly | QIODevice::Truncate));
            QByteArray block(64 * 1024, '\0');
            auto *rng = QRandomGenerator::global();
            for (int i = 0; i < 160; ++i) { // 160 * 64KB = 10MB
                auto *words = reinterpret_cast<quint32 *>(block.data());
                for (int w = 0; w < block.size() / 4; ++w) {
                    words[w] = rng->generate();
                }
                QCOMPARE(src.write(block), block.size());
            }
            src.close();
        }
        const QByteArray expectedHash = sha256OfFile(sourcePath);
        QVERIFY(!expectedHash.isEmpty());

        const QString recvDir = tempDir.filePath(QStringLiteral("received"));

        TransferManager alice(QStringLiteral("id-alice"), QStringLiteral("Alice"), QStringLiteral("windows"));
        TransferManager bob(QStringLiteral("id-bob"), QStringLiteral("Bob"), QStringLiteral("android"));
        bob.setDownloadDirectory(recvDir);

        QVERIFY(alice.startServer(0));
        QVERIFY(bob.startServer(0));

        alice.connectToDevice(QStringLiteral("id-bob"), QStringLiteral("Bob"), QStringLiteral("android"),
                              QStringLiteral("127.0.0.1"), bob.serverPort());

        QTRY_VERIFY_WITH_TIMEOUT(bob.hasIncomingRequest(), 3000);
        bob.acceptIncomingRequest(QStringLiteral("id-alice"));

        QTRY_COMPARE_WITH_TIMEOUT(alice.activePeerState(), static_cast<int>(SessionState::Connected), 3000);
        QTRY_COMPARE_WITH_TIMEOUT(bob.activePeerState(), static_cast<int>(SessionState::Connected), 3000);

        QSignalSpy bobFileDoneSpy(&bob, &TransferManager::fileTransferCompleted);

        // Start streaming 10MB file and interleave a text message during transfer
        alice.sendFiles({QUrl::fromLocalFile(sourcePath)});
        alice.sendText(QStringLiteral("Interleaved text during 10MB file transfer"));

        QTRY_COMPARE_WITH_TIMEOUT(bobFileDoneSpy.count(), 1, 15000);

        const QString savedPath = bobFileDoneSpy.at(0).at(2).toString();
        QVERIFY(QFile::exists(savedPath));
        QCOMPARE(QFileInfo(savedPath).size(), QFileInfo(sourcePath).size());
        QCOMPARE(sha256OfFile(savedPath), expectedHash);

        // Verify interleaved text message also arrived on Bob's session
        PeerSession *bobSession = bob.sessionForPeer(QStringLiteral("id-alice"));
        QVERIFY(bobSession != nullptr);
        auto *bobModel = bobSession->messages();
        QTRY_VERIFY_WITH_TIMEOUT(bobModel->rowCount() >= 2, 3000);

        bool foundText = false;
        for (int i = 0; i < bobModel->rowCount(); ++i) {
            const QModelIndex idx = bobModel->index(i);
            if (bobModel->data(idx, MessageListModel::KindRole).toString() == QLatin1String("text")
                && bobModel->data(idx, MessageListModel::TextRole).toString()
                       == QLatin1String("Interleaved text during 10MB file transfer")) {
                foundText = true;
            }
        }
        QVERIFY(foundText);
    }

    void testLiveDeviceRenameSync()
    {
        TransferManager alice(QStringLiteral("id-alice"), QStringLiteral("Alice"), QStringLiteral("windows"));
        TransferManager bob(QStringLiteral("id-bob"), QStringLiteral("Bob"), QStringLiteral("android"));
        QVERIFY(alice.startServer(0));
        QVERIFY(bob.startServer(0));

        alice.connectToDevice(QStringLiteral("id-bob"), QStringLiteral("Bob"), QStringLiteral("android"),
                              QStringLiteral("127.0.0.1"), bob.serverPort());
        QTRY_VERIFY_WITH_TIMEOUT(bob.hasIncomingRequest(), 3000);
        bob.acceptIncomingRequest(QStringLiteral("id-alice"));

        QTRY_COMPARE_WITH_TIMEOUT(alice.activePeerState(), static_cast<int>(SessionState::Connected), 3000);
        QTRY_COMPARE_WITH_TIMEOUT(bob.activePeerState(), static_cast<int>(SessionState::Connected), 3000);

        QSignalSpy bobRenameSpy(&bob, &TransferManager::peerInfoUpdated);
        alice.setLocalDeviceName(QStringLiteral("Alice-Office"));
        QTRY_COMPARE_WITH_TIMEOUT(bobRenameSpy.count(), 1, 3000);
        QCOMPARE(bob.activePeerName(), QStringLiteral("Alice-Office"));
    }

    void testGroupChatHostRelayAndDirectFileFetch()
    {
        QTemporaryDir tempDir;
        QVERIFY(tempDir.isValid());

        const QString srcFilePath = tempDir.filePath(QStringLiteral("group_doc.bin"));
        {
            QFile f(srcFilePath);
            QVERIFY(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
            QByteArray data(256 * 1024, 'G'); // 256 KB
            QCOMPARE(f.write(data), data.size());
            f.close();
        }
        const QByteArray expectedHash = sha256OfFile(srcFilePath);

        TransferManager hostTm(QStringLiteral("id-host"), QStringLiteral("HostPC"), QStringLiteral("windows"));
        TransferManager memberTm(QStringLiteral("id-mem"), QStringLiteral("PhoneA"), QStringLiteral("android"));
        memberTm.setDownloadDirectory(tempDir.filePath(QStringLiteral("member_dl")));
        QVERIFY(hostTm.startServer(0));
        QVERIFY(memberTm.startServer(0));

        GroupManager hostGm(QStringLiteral("id-host"), QStringLiteral("HostPC"), QStringLiteral("windows"), &hostTm);
        GroupManager memberGm(QStringLiteral("id-mem"), QStringLiteral("PhoneA"), QStringLiteral("android"), &memberTm);

        QObject::connect(&hostTm, &TransferManager::incomingGroupJoin,
                         &hostGm, &GroupManager::onIncomingGroupJoin);
        QObject::connect(&memberTm, &TransferManager::incomingGroupJoin,
                         &memberGm, &GroupManager::onIncomingGroupJoin);

        const QString gid = hostGm.createGroup(QStringLiteral("ProjectRoom"), QStringLiteral("1234"));
        QVERIFY(!gid.isEmpty());
        QCOMPARE(hostGm.activeGroupMemberCount(), 1);

        // Wrong PIN should be rejected
        QSignalSpy rejectSpy(&memberGm, &GroupManager::groupNotice);
        memberGm.joinGroup(gid, QStringLiteral("ProjectRoom"), QStringLiteral("id-host"), QStringLiteral("HostPC"),
                           QStringLiteral("127.0.0.1"), hostTm.serverPort(), QStringLiteral("0000"));
        QTRY_COMPARE_WITH_TIMEOUT(rejectSpy.count(), 1, 3000);
        QVERIFY(!memberGm.activeGroupIsJoined());

        // Correct PIN should join cleanly
        memberGm.joinGroup(gid, QStringLiteral("ProjectRoom"), QStringLiteral("id-host"), QStringLiteral("HostPC"),
                           QStringLiteral("127.0.0.1"), hostTm.serverPort(), QStringLiteral("1234"));
        QTRY_VERIFY_WITH_TIMEOUT(memberGm.activeGroupIsJoined(), 3000);
        QTRY_COMPARE_WITH_TIMEOUT(hostGm.activeGroupMemberCount(), 2, 3000);
        QCOMPARE(memberGm.activeGroupMemberCount(), 2);

        // Group text relay
        memberGm.sendText(QStringLiteral("Hello Group!"));
        auto *hostMsgs = qobject_cast<MessageListModel *>(hostGm.activeGroupMessageModel());
        QVERIFY(hostMsgs != nullptr);
        QTRY_VERIFY_WITH_TIMEOUT(hostMsgs->rowCount() >= 3, 3000); // created + joined + text

        // Group file announce + on-demand 64KB direct fetch
        hostGm.sendFiles({QUrl::fromLocalFile(srcFilePath)});
        auto *memberMsgs = qobject_cast<MessageListModel *>(memberGm.activeGroupMessageModel());
        QVERIFY(memberMsgs != nullptr);

        QString announcedTransferId;
        QTRY_VERIFY_WITH_TIMEOUT([&]() {
            for (int i = 0; i < memberMsgs->rowCount(); ++i) {
                const QModelIndex idx = memberMsgs->index(i);
                if (memberMsgs->data(idx, MessageListModel::KindRole).toString() == QLatin1String("file")) {
                    announcedTransferId = memberMsgs->data(idx, MessageListModel::MsgIdRole).toString();
                    return true;
                }
            }
            return false;
        }(), 3000);

        memberGm.downloadGroupFile(announcedTransferId);
        QTRY_VERIFY_WITH_TIMEOUT([&]() {
            const ChatMessage *m = memberMsgs->findMessage(announcedTransferId);
            return m && m->status == QLatin1String("completed");
        }(), 5000);

        const ChatMessage *downloaded = memberMsgs->findMessage(announcedTransferId);
        QVERIFY(downloaded != nullptr);
        QCOMPARE(sha256OfFile(downloaded->filePath), expectedHash);

        // Disband group
        QSignalSpy disbandSpy(&memberGm, &GroupManager::groupNotice);
        hostGm.leaveOrDisbandActiveGroup();
        QTRY_VERIFY_WITH_TIMEOUT(disbandSpy.count() >= 1, 3000);
        QVERIFY(!memberGm.activeGroupIsJoined());
    }

    void testDeviceOnlineOfflineToggle()
    {
        constexpr quint16 kTestPort = 45499;
        DeviceDiscovery alice(QStringLiteral("dev-a"), QStringLiteral("AlicePC"), QStringLiteral("AlicePC"),
                              QStringLiteral("windows"), 45501);
        DeviceDiscovery bob(QStringLiteral("dev-b"), QStringLiteral("BobPhone"), QStringLiteral("BobPhone"),
                            QStringLiteral("android"), 45502);
        alice.start(kTestPort);
        bob.start(kTestPort);

        QTRY_COMPARE_WITH_TIMEOUT(bob.rowCount(), 1, 3000);

        // Alice goes offline -> Bob removes Alice immediately without waiting 6s timeout
        alice.setDiscoverable(false);
        QVERIFY(!alice.isOnline());
        QTRY_COMPARE_WITH_TIMEOUT(bob.rowCount(), 0, 2000);

        // Alice goes back online -> Bob rediscovers Alice immediately
        alice.setDiscoverable(true);
        QVERIFY(alice.isOnline());
        QTRY_COMPARE_WITH_TIMEOUT(bob.rowCount(), 1, 3000);

        alice.stop();
        bob.stop();
    }

    void testClipboardImageCopyAndPaste()
    {
        QTemporaryDir tmpDir;
        QVERIFY(tmpDir.isValid());

        const QString srcImgPath = tmpDir.filePath(QStringLiteral("sample.png"));
        QImage img(32, 32, QImage::Format_ARGB32);
        img.fill(QColor(59, 130, 246));
        QVERIFY(img.save(srcImgPath, "PNG"));

        QVERIFY(!ClipboardBridge::copyImageToClipboard(tmpDir.filePath(QStringLiteral("missing.png"))));
        QVERIFY(ClipboardBridge::copyImageToClipboard(srcImgPath));
        QVERIFY(ClipboardBridge::hasClipboardImage());

        const QList<QUrl> pasted = ClipboardBridge::saveClipboardImagesToTemp();
        QCOMPARE(pasted.size(), 1);
        QVERIFY(pasted.first().isLocalFile());

        const QImage reloaded(pasted.first().toLocalFile());
        QVERIFY(!reloaded.isNull());
        QCOMPARE(reloaded.size(), QSize(32, 32));

        ClipboardBridge::copyText(QStringLiteral("plain text only"));
        QVERIFY(!ClipboardBridge::hasClipboardImage());
    }

    void testWindowsScreenCropAndOcr()
    {
        QTemporaryDir tmpDir;
        QVERIFY(tmpDir.isValid());

        const QString srcImgPath = tmpDir.filePath(QStringLiteral("ocr_sample.png"));
        QImage img(420, 120, QImage::Format_ARGB32);
        img.fill(Qt::white);
        {
            QPainter painter(&img);
            painter.setPen(Qt::black);
            painter.setFont(QFont(QStringLiteral("Microsoft YaHei UI"), 24));
            painter.drawText(img.rect(), Qt::AlignCenter, QStringLiteral("LanDrop 2026"));
        }
        QVERIFY(img.save(srcImgPath, "PNG"));

        WindowsScreenCapture capture;
        const QUrl croppedUrl = capture.cropAndSave(srcImgPath, 10, 10, 400, 100, 1.0);
        QVERIFY(croppedUrl.isValid());
        QVERIFY(croppedUrl.isLocalFile());

        const QImage croppedImg(croppedUrl.toLocalFile());
        QVERIFY(!croppedImg.isNull());
        QCOMPARE(croppedImg.size(), QSize(400, 100));

#ifdef Q_OS_WIN
        QSignalSpy ocrSpy(&capture, &WindowsScreenCapture::ocrCompleted);
        capture.recognizeTextAsync(croppedUrl.toLocalFile());
        QTRY_VERIFY_WITH_TIMEOUT(ocrSpy.count() == 1, 10000);

        const QList<QVariant> args = ocrSpy.takeFirst();
        QVERIFY2(args.at(0).toBool(), qPrintable(args.at(2).toString()));
        const QString recognized = args.at(1).toString();
        QVERIFY2(recognized.contains(QStringLiteral("LanDrop"), Qt::CaseInsensitive)
                     || recognized.contains(QStringLiteral("2026")),
                 qPrintable(QStringLiteral("Unexpected OCR output: ") + recognized));
#endif
    }

    void testWindowsScreenRecorderLifecycle()
    {
        WindowsScreenRecorder recorder;
        QVERIFY(!recorder.defaultSaveDir().isEmpty());
        recorder.setFps(24);
        QCOMPARE(recorder.fps(), 24);
        recorder.setMicEnabled(false);
        QVERIFY(!recorder.isMicEnabled());

#if defined(Q_OS_WIN) && defined(LANDROP_HAS_MULTIMEDIA)
        QVERIFY(recorder.isSupported());
        QSignalSpy doneSpy(&recorder, &WindowsScreenRecorder::recordingCompleted);
        QSignalSpy errSpy(&recorder, &WindowsScreenRecorder::recordingError);

        QVERIFY(recorder.startRegionRecording(0, 0, 0, 0, 1707, 1067, 1.5));
        QVERIFY(recorder.isRecording());
        QTest::qWait(500);

        recorder.pauseRecording();
        QVERIFY(recorder.isPaused());
        QTest::qWait(200);

        recorder.resumeRecording();
        QVERIFY(!recorder.isPaused());
        QTest::qWait(400);

        recorder.stopRecording();
        QTRY_VERIFY_WITH_TIMEOUT(doneSpy.count() == 1 || errSpy.count() > 0, 8000);
        QVERIFY2(errSpy.isEmpty(), errSpy.isEmpty() ? "" : qPrintable(errSpy.first().first().toString()));
        QCOMPARE(doneSpy.count(), 1);

        const QString tempMp4 = doneSpy.first().at(0).toString();
        QVERIFY(QFileInfo::exists(tempMp4));
        QVERIFY(QFileInfo(tempMp4).size() > 0);

        QTemporaryDir outDir;
        QVERIFY(outDir.isValid());
        const QString savedPath = recorder.saveRecording(tempMp4, outDir.path(), QStringLiteral("demo_rec.mp4"));
        QVERIFY(!savedPath.isEmpty());
        QVERIFY(QFileInfo::exists(savedPath));
        QVERIFY(QFileInfo(savedPath).size() > 0);
        QVERIFY(!QFileInfo::exists(tempMp4));

        if (WindowsScreenRecorder::hasMicrophone()) {
            WindowsScreenRecorder micRecorder;
            micRecorder.setMicEnabled(true);
            QSignalSpy micDone(&micRecorder, &WindowsScreenRecorder::recordingCompleted);
            QSignalSpy micErr(&micRecorder, &WindowsScreenRecorder::recordingError);
            QVERIFY(micRecorder.startRegionRecording(0, 0, 0, 0, 640, 480, 1.0));
            QTest::qWait(400);
            micRecorder.stopRecording();
            QTRY_VERIFY_WITH_TIMEOUT(micDone.count() == 1 || micErr.count() > 0, 8000);
            if (micDone.count() == 1) {
                micRecorder.discardTempFile(micDone.first().at(0).toString());
            }
        }
#endif
    }

    void testOllamaClientAndAiController()
    {
        QTemporaryDir outDir;
        QVERIFY(outDir.isValid());

        AiAssistantController ai;
        QCOMPARE(ai.ocrEngine(), QStringLiteral("system"));
        QCOMPARE(ai.ocrModel(), QStringLiteral("longwayxu/xiaomi-ocr-0:bf16"));
        QCOMPARE(ai.translateModel(), QStringLiteral("qwen2.5:3b"));
        QCOMPARE(ai.translateHotkey(), QStringLiteral("Ctrl+Alt+T"));
        QCOMPARE(ai.screenshotHotkey(), QStringLiteral("Ctrl+Alt+A"));

        // Verify extensible supported languages and swap
        QCOMPARE(ai.supportedLanguages(), QStringList({QStringLiteral("中文"), QStringLiteral("英文")}));
        ai.addSupportedLanguage(QStringLiteral("日文"));
        QVERIFY(ai.supportedLanguages().contains(QStringLiteral("日文")));
        ai.setSourceLanguage(QStringLiteral("英文"));
        ai.setTargetLanguage(QStringLiteral("日文"));
        ai.swapTranslationLanguages();
        QCOMPARE(ai.sourceLanguage(), QStringLiteral("日文"));
        QCOMPARE(ai.targetLanguage(), QStringLiteral("英文"));
        ai.removeSupportedLanguage(QStringLiteral("日文"));
        QCOMPARE(ai.supportedLanguages(), QStringList({QStringLiteral("中文"), QStringLiteral("英文")}));
        ai.setSourceLanguage(QStringLiteral("自动检测"));
        ai.setTargetLanguage(QStringLiteral("中文"));

        // Verify custom hotkey updates and duplicate conflict guard
        QSignalSpy conflictSpy(&ai, &AiAssistantController::hotkeyConflict);
        ai.setTranslateHotkey(ai.screenshotHotkey());
        QCOMPARE(conflictSpy.count(), 1);
        QCOMPARE(ai.translateHotkey(), QStringLiteral("Ctrl+Alt+T"));

        // Verify per-model profiles are isolated across models
        const QVariantMap pOcr = ai.getModelProfile(QStringLiteral("longwayxu/xiaomi-ocr-0:bf16"), QStringLiteral("ocr"));
        const QVariantMap pTr = ai.getModelProfile(QStringLiteral("qwen2.5:3b"), QStringLiteral("translate"));
        QCOMPARE(pOcr.value(QStringLiteral("temperature")).toDouble(), 0.0);
        QCOMPARE(pTr.value(QStringLiteral("temperature")).toDouble(), 0.1);
        ai.saveModelProfile(QStringLiteral("custom_test_model"),
                            {{QStringLiteral("temperature"), 0.42}, {QStringLiteral("topP"), 0.77}});
        QCOMPARE(ai.getModelProfile(QStringLiteral("custom_test_model")).value(QStringLiteral("temperature")).toDouble(), 0.42);
        QCOMPARE(ai.getModelProfile(QStringLiteral("qwen2.5:3b"), QStringLiteral("translate")).value(QStringLiteral("temperature")).toDouble(), 0.1);
        ai.resetModelProfile(QStringLiteral("custom_test_model"));

        QSignalSpy modelsSpy(&ai, &AiAssistantController::modelsRefreshed);
        QSignalSpy feedbackSpy(&ai, &AiAssistantController::modelRefreshFeedback);
        ai.refreshModels();
        QTRY_VERIFY_WITH_TIMEOUT(modelsSpy.count() >= 1 && feedbackSpy.count() >= 1, 8000);
        if (!modelsSpy.last().at(0).toBool()) {
            QVERIFY(!feedbackSpy.last().at(0).toBool());
            QVERIFY(!feedbackSpy.last().at(2).toString().isEmpty());
            QSKIP("Local Ollama service not reachable in this test run");
        }
        QVERIFY(feedbackSpy.last().at(0).toBool());
        QVERIFY(feedbackSpy.last().at(1).toInt() >= 2);
        QVERIFY(!feedbackSpy.last().at(2).toString().isEmpty());

        const QStringList models = ai.availableModels();
        QVERIFY(models.contains(QStringLiteral("qwen2.5:3b")));
        QVERIFY(models.contains(QStringLiteral("longwayxu/xiaomi-ocr-0:bf16")));

        // 1. Live EN->ZH and ZH->EN translation via qwen2.5:3b
        QSignalSpy trSpy(&ai, &AiAssistantController::translationFinished);
        ai.translateText(QStringLiteral("TransferManager::"), QStringLiteral("en2zh"));
        QTRY_VERIFY_WITH_TIMEOUT(trSpy.count() == 1, 120000);
        QVERIFY(trSpy.first().at(0).toBool());
        const QString trOut = trSpy.first().at(1).toString().trimmed();
        QVERIFY(!trOut.isEmpty());
        QVERIFY(trOut != QStringLiteral("TransferManager::"));

        ai.translateText(QStringLiteral("需求与变更"), QStringLiteral("中文"), QStringLiteral("英文"));
        QTRY_VERIFY_WITH_TIMEOUT(trSpy.count() == 2, 120000);
        QVERIFY(trSpy.at(1).at(0).toBool());
        const QString zhEnOut = trSpy.at(1).at(1).toString().trimmed();
        QVERIFY(!zhEnOut.isEmpty());
        QVERIFY(zhEnOut != QStringLiteral("需求与变更"));

        ai.suggestNames(QStringLiteral("修复大文件传输断网崩溃"), QStringLiteral("branch"));
        QTRY_VERIFY_WITH_TIMEOUT(trSpy.count() == 3, 120000);
        QVERIFY(trSpy.at(2).at(0).toBool());
        const QString namingOut = trSpy.at(2).at(1).toString().trimmed();
        QVERIFY(namingOut.contains(QStringLiteral("1.")));
        QVERIFY(namingOut.contains(QStringLiteral("2.")));
        QVERIFY(namingOut.contains(QStringLiteral("3.")));

        // 2. Live Image -> Markdown OCR via longwayxu/xiaomi-ocr-0:bf16
        const QString imgPath = outDir.filePath(QStringLiteral("ocr_sample.png"));
        QImage img(480, 140, QImage::Format_ARGB32);
        img.fill(Qt::white);
        QPainter p(&img);
        p.setPen(Qt::black);
        p.setFont(QFont(QStringLiteral("Segoe UI"), 24, QFont::Bold));
        p.drawText(img.rect(), Qt::AlignCenter, QStringLiteral("Lanora 2026"));
        p.end();
        QVERIFY(img.save(imgPath, "PNG"));

        const QString prevOutDir = ai.ocrOutputDir();
        ai.setOcrOutputDir(outDir.path());
        QSignalSpy docSpy(&ai, &AiAssistantController::documentOcrFinished);
        ai.processDocumentOcr(QUrl::fromLocalFile(imgPath));
        QTRY_VERIFY_WITH_TIMEOUT(docSpy.count() == 1, 120000);
        ai.setOcrOutputDir(prevOutDir);

        QVERIFY(docSpy.first().at(0).toBool());
        const QString mdPath = docSpy.first().at(1).toString();
        const QString mdText = docSpy.first().at(2).toString();
        QVERIFY(QFile::exists(mdPath));
        QVERIFY(mdPath.endsWith(QStringLiteral(".md")));
        QVERIFY(!mdText.trimmed().isEmpty());

        // 3. Test buttons: verify testTranslateModel and testOcrModel emit modelTestFinished
        QSignalSpy testSpy(&ai, &AiAssistantController::modelTestFinished);
        ai.testTranslateModel();
        QTRY_VERIFY_WITH_TIMEOUT(testSpy.count() >= 1, 120000);
        QCOMPARE(testSpy.last().at(0).toString(), QStringLiteral("translate"));
        QVERIFY(testSpy.last().at(2).toBool());

        ai.testOcrModel();
        QTRY_VERIFY_WITH_TIMEOUT(testSpy.count() >= 2, 120000);
        QCOMPARE(testSpy.last().at(0).toString(), QStringLiteral("ocr"));
        QVERIFY(testSpy.last().at(2).toBool());
    }

    void testRemoteDesktopProtocolAndLoopback()
    {
        RemoteVideoFrameData vf;
        vf.seq = 42;
        vf.screenW = 1280;
        vf.screenH = 720;
        vf.rectX = 100;
        vf.rectY = 200;
        vf.rectW = 320;
        vf.rectH = 180;
        vf.keyFrame = false;
        vf.jpegBytes = QByteArray("FAKEJPEGDATA");

        const QByteArray encodedVf = RemoteProtocol::encodeVideoFrame(vf);
        RemoteVideoFrameData decodedVf;
        QVERIFY(RemoteProtocol::decodeVideoFrame(encodedVf, decodedVf));
        QCOMPARE(decodedVf.seq, 42U);
        QCOMPARE(decodedVf.screenW, static_cast<quint16>(1280));
        QCOMPARE(decodedVf.rectX, static_cast<quint16>(100));
        QCOMPARE(decodedVf.keyFrame, false);
        QCOMPARE(decodedVf.jpegBytes, QByteArray("FAKEJPEGDATA"));

        RemoteInputEventData ev;
        ev.kind = RemoteInputKind::TextInput;
        ev.nx = 0.25f;
        ev.ny = 0.75f;
        ev.param1 = 1;
        ev.param2 = 120;
        ev.text = QStringLiteral("Lanora远程控制");

        const QByteArray encodedEv = RemoteProtocol::encodeInputEvent(ev);
        RemoteInputEventData decodedEv;
        QVERIFY(RemoteProtocol::decodeInputEvent(encodedEv, decodedEv));
        QCOMPARE(decodedEv.kind, RemoteInputKind::TextInput);
        QVERIFY(qAbs(decodedEv.nx - 0.25f) < 0.001f);
        QCOMPARE(decodedEv.text, QStringLiteral("Lanora远程控制"));

        TransferManager hostTm(QStringLiteral("host-r"), QStringLiteral("HostPC"), QStringLiteral("windows"));
        TransferManager viewerTm(QStringLiteral("view-r"), QStringLiteral("ViewerPhone"), QStringLiteral("android"));
        QVERIFY(hostTm.startServer(0));
        QVERIFY(viewerTm.startServer(0));

        RemoteDesktopController hostCtrl(&hostTm);
        RemoteDesktopController viewerCtrl(&viewerTm);

        QSignalSpy incSpy(&hostCtrl, &RemoteDesktopController::incomingControlRequest);

        viewerTm.connectToDevice(QStringLiteral("host-r"), QStringLiteral("HostPC"), QStringLiteral("windows"),
                                 QStringLiteral("127.0.0.1"), hostTm.serverPort());
        QTRY_VERIFY_WITH_TIMEOUT(hostTm.hasIncomingRequest(), 5000);
        hostTm.acceptIncomingRequest(QStringLiteral("view-r"));
        QTRY_COMPARE_WITH_TIMEOUT(viewerTm.activePeerState(), static_cast<int>(SessionState::Connected), 5000);

        viewerCtrl.requestControl(QStringLiteral("host-r"), QStringLiteral("HostPC"));
        QTRY_COMPARE_WITH_TIMEOUT(incSpy.count(), 1, 5000);
        QCOMPARE(incSpy.first().at(0).toString(), QStringLiteral("view-r"));

        hostCtrl.acceptIncomingControl();
        QTRY_VERIFY_WITH_TIMEOUT(viewerCtrl.isViewing(), 5000);
        QVERIFY(hostCtrl.isHosting());
        QVERIFY(viewerCtrl.remoteWidth() > 0);

        viewerCtrl.stopControl();
        QTRY_VERIFY_WITH_TIMEOUT(!hostCtrl.isHosting(), 5000);
        QVERIFY(!viewerCtrl.isViewing());
    }
};

QTEST_MAIN(LanDropTests)
#include "test_landrop.moc"
