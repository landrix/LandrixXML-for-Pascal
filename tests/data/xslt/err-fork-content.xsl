<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:fork holding another instruction: XTSE0010 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:fork>
        <xsl:sequence select="1"/>
        <xsl:value-of select="2"/>
      </xsl:fork>
    </out>
  </xsl:template>
</xsl:stylesheet>
