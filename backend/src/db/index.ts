import { PrismaClient } from "@prisma/client";
import { InMemoryTutorRepository } from "./memory-repository";
import { PrismaTutorRepository } from "./prisma-repository";
import type { TutorRepository } from "./repository";

export function createRepository(): { repo: TutorRepository; close: () => Promise<void>; persistent: boolean } {
  if (!process.env.DATABASE_URL) {
    return {
      repo: new InMemoryTutorRepository(),
      close: async () => {},
      persistent: false,
    };
  }
  const prisma = new PrismaClient();
  return {
    repo: new PrismaTutorRepository(prisma),
    close: () => prisma.$disconnect(),
    persistent: true,
  };
}
