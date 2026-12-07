# Passages about reading for the login pages, a different one each day. Public
# domain, word for word from Wikisource; the marked sentence sits between the
# text around it.
module PassagesHelper
  Passage = Data.define(:before, :marked, :after, :source)

  PASSAGES = [
    Passage.new(
      before: "I tell you that it is the sign of an overnice appetite to toy with many dishes; for when they are manifold and varied, they cloy but do not nourish. So you should always read standard authors; and when you crave a change, fall back upon those whom you read before. Each day acquire something that will fortify you against poverty, against death, indeed against other misfortunes as well; and after you have run over many thoughts, select one to be thoroughly digested that day. This is my own custom;",
      marked: "from the many things which I have read, I claim some one part for myself.",
      after: "The thought for to-day is one which I discovered in Epicurus; for I am wont to cross over even into the enemy’s camp,—not as a deserter, but as a scout. He says: “Contented poverty is an honourable estate.” Indeed, if it be contented, it is not poverty at all. It is not the man who has too little, but the man who craves more, that is poor. What does it matter how much a man has laid up in his safe, or in his warehouse, how large are his flocks and how fat his dividends, if he covets his",
      source: "Seneca, Letters to Lucilius, about AD 65"
    ),
    Passage.new(
      before: "Crafty men contemn studies, simple men admire them, and wise men use them, for they teach not their own use; but that is a wisdom without them, and above them, won by observation. Read not to contradict and confute; nor to believe and take for granted; nor to find talk and discourse; but to weigh and consider.",
      marked: "Some books are to be tasted, others to be swallowed, and some few to be chewed and digested;",
      after: "that is, some books are to be read only in parts; others to be read, but not curiously; and some few to be read wholly, and with diligence and attention. Some books also may be read by deputy, and extracts made of them by others; but that would be only in the less important arguments, and the meaner sort of books",
      source: "Francis Bacon, Of Studies, 1625"
    ),
    Passage.new(
      before: "And great and heroic men have existed, who had almost no other information than by the printed page. I only would say, that it needs a strong head to bear that diet. One must be an inventor to read well. As the proverb says, “He that would bring home the wealth of the Indies, must carry out the wealth of the Indies.”",
      marked: "There is then creative reading as well as creative writing.",
      after: "When the mind is braced by labor and invention, the page of whatever book we read becomes luminous with manifold allusion. Every sentence is doubly significant, and the sense of our author is as broad as the world. We then see, what is always true, that, as the seer’s hour of vision is short and rare among heavy days",
      source: "Ralph Waldo Emerson, The American Scholar, 1837"
    )
  ].freeze

  # By the day, so the code page shows the one the login page did.
  def passage_of_the_day
    PASSAGES[Date.current.jd % PASSAGES.size]
  end
end
