<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:exsl="http://exslt.org/common" exclude-result-prefixes="exsl">
  <!-- several nodes: EXSLT gives them all back -->
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:template match="/">
    <n><xsl:value-of select="count(exsl:node-set(/order/line))"/></n>
  </xsl:template>
</xsl:stylesheet>
