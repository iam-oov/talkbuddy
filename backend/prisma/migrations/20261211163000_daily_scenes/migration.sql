-- AlterTable
ALTER TABLE "CurriculumUnit" ADD COLUMN "sceneSeeds" JSONB NOT NULL DEFAULT '[]';

-- AlterTable
ALTER TABLE "StudySession" ADD COLUMN "scene" JSONB;

-- CreateTable
CREATE TABLE "DailySceneCache" (
    "id" TEXT NOT NULL,
    "learnerId" TEXT NOT NULL,
    "unitId" TEXT NOT NULL,
    "dayKey" TEXT NOT NULL,
    "scene" JSONB NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "DailySceneCache_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "DailySceneCache_learnerId_unitId_dayKey_key" ON "DailySceneCache"("learnerId", "unitId", "dayKey");

-- AddForeignKey
ALTER TABLE "DailySceneCache" ADD CONSTRAINT "DailySceneCache_learnerId_fkey" FOREIGN KEY ("learnerId") REFERENCES "Learner"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "DailySceneCache" ADD CONSTRAINT "DailySceneCache_unitId_fkey" FOREIGN KEY ("unitId") REFERENCES "CurriculumUnit"("id") ON DELETE CASCADE ON UPDATE CASCADE;
