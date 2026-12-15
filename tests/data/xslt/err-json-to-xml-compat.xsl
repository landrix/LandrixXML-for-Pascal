<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <!-- XPath 1.0 compatibility mode: json-to-xml of no node parses "" -->
  <xsl:template match="/">
    <out><xsl:value-of select="count(json-to-xml(/missing))"/></out>
  </xsl:template>
</xsl:stylesheet>
