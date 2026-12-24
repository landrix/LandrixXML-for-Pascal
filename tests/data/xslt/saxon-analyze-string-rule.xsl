<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:analyze-string has no current template rule: xsl:next-match in
     it is XTDE0560 (XSLT 3.0 6.8) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:analyze-string select="'a1'" regex="[0-9]">
        <xsl:matching-substring><m><xsl:next-match/></m></xsl:matching-substring>
      </xsl:analyze-string>
    </out>
  </xsl:template>
</xsl:stylesheet>
