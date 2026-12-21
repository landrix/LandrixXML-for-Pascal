<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:assert with assertions disabled (the default): nothing happens,
     not even for a test that fails or a message that would -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:assert test="false()">never</xsl:assert>
      <xsl:assert test="1 div 0" select="error()"/>
      <xsl:assert test="true()"/>
      <done/>
    </out>
  </xsl:template>
</xsl:stylesheet>
