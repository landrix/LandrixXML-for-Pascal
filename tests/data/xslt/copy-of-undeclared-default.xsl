<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" exclude-result-prefixes="#all">
  <!-- xmlns="" on an element with a prefix is copied: the element has the
       default namespace of the place of the copy, not that of its parent -->
  <xsl:output omit-xml-declaration="yes" indent="no"/>
  <xsl:variable name="v" as="element()"><xsl:copy-of select="/*"/></xsl:variable>
  <xsl:template match="/">
    <r>
      <a><xsl:copy-of select="*"/></a>
      <b><xsl:sequence select="$v"/></b>
      <c>
        <xsl:for-each select="$v//*[@ref]">
          <xsl:value-of select="'[' || namespace-uri-from-QName(resolve-QName(@ref, .)) || ']'"/>
        </xsl:for-each>
      </c>
      <o xmlns="urn:o">
        <a><xsl:copy-of select="*"/></a>
        <b><xsl:sequence select="copy-of(*)"/></b>
        <c><xsl:sequence select="snapshot(//*[@ref])/ancestor::*[last()]"/></c>
        <d><xsl:copy-of select="//*[@ref]"/></d>
      </o>
    </r>
  </xsl:template>
</xsl:stylesheet>
