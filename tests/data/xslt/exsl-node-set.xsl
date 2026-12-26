<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:exsl="http://exslt.org/common" exclude-result-prefixes="exsl">
  <!-- node-set() of EXSLT on a temporary tree and a string -->
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:variable name="lines">
    <xsl:for-each select="/order/line">
      <l q="{@qty}"><xsl:value-of select="."/></l>
    </xsl:for-each>
  </xsl:variable>
  <xsl:template match="/">
    <out available="{function-available('exsl:node-set')}">
      <xsl:for-each select="exsl:node-set($lines)/l">
        <xsl:sort select="@q" data-type="number" order="descending"/>
        <xsl:copy-of select="."/>
      </xsl:for-each>
      <s><xsl:value-of select="exsl:node-set('text')"/></s>
    </out>
  </xsl:template>
</xsl:stylesheet>
