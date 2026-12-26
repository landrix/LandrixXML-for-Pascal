<?xml version="1.0"?>
<!-- General comparisons with a long list: strings, nodes, a list built anew, values that are
     not compared as text (numbers, xs:anyURI), the operands in both orders -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
  <xsl:output method="xml" indent="no" omit-xml-declaration="yes"/>
  <xsl:variable name="strings" as="xs:string*" select="(1 to 100) ! concat('K', . * 2)"/>
  <xsl:variable name="nodes" select="/r/codes/c"/>
  <xsl:variable name="atoms" select="data(/r/codes/c)"/>
  <xsl:variable name="mixed" select="$strings, 7"/>
  <xsl:variable name="numbers" select="1 to 50"/>
  <xsl:variable name="uris" select="(1 to 40) ! xs:anyURI(concat('K', .))"/>

  <xsl:template match="/">
    <out>
      <a><xsl:value-of select="r/id[. = $strings]"/></a>
      <b><xsl:value-of select="r/id[$strings = .]"/></b>
      <c><xsl:value-of select="r/id[@a = $strings]"/></c>
      <d><xsl:value-of select="r/id[. = $nodes]"/></d>
      <e><xsl:value-of select="r/id[@a = $nodes]"/></e>
      <f><xsl:value-of select="r/id[$atoms = @a]"/></f>
      <g><xsl:value-of select="r/id = $strings, r/id = $nodes, $nodes = $strings, $strings = 'none', () = $strings"/></g>
      <h><xsl:value-of select="r/n[. = $numbers]" separator=","/></h>
      <i><xsl:value-of select="r/id[. = $uris]"/></i>
      <j><xsl:value-of select="r/id[xs:anyURI(.) = $strings]"/></j>
      <k><xsl:value-of select="for $s in ('K2', 'K3', 'K200', 'K202') return $s = $strings"/></k>
      <l><xsl:value-of select="for $s in ('K2', 'K3') return $s != $strings"/></l>
      <m><xsl:value-of select="r/id[not(. = (codes, $strings))]"/></m>
      <n><xsl:value-of select="for $i in 1 to 4 return concat('K', $i) = ('K4', for $j in 50 to 90 return concat('K', $j))"/></n>
      <o><xsl:for-each select="r/id[. = $strings][. = $nodes]">
        <xsl:value-of select="'K10' = $strings and 'K10' = $nodes"/>
      </xsl:for-each></o>
      <xsl:for-each select="1 to 3">
        <xsl:try>
          <xsl:sequence select="exists($mixed[. = 'K200']) and 'x' = $mixed"/>
          <xsl:catch><error/></xsl:catch>
        </xsl:try>
      </xsl:for-each>
    </out>
  </xsl:template>
</xsl:stylesheet>
