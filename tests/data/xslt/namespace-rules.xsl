<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- template rules for namespace nodes: built-in rules, default
       priorities, next-match, the context item -->
  <xsl:output indent="yes"/>
  <xsl:mode name="text" on-no-match="text-only-copy"/>
  <xsl:mode name="deep" on-no-match="deep-copy"/>
  <xsl:mode name="shallow" on-no-match="shallow-copy"/>
  <xsl:mode name="deep-skip" on-no-match="deep-skip"/>
  <xsl:mode name="shallow-skip" on-no-match="shallow-skip"/>
  <xsl:mode name="typed" typed="yes"/>
  <xsl:template match="/">
    <xsl:variable name="n" select="/*/*[1]/namespace::p"/>
    <xsl:variable name="deep" as="node()*"><xsl:apply-templates select="$n" mode="deep"/></xsl:variable>
    <xsl:variable name="shallow" as="node()*"><xsl:apply-templates select="$n" mode="shallow"/></xsl:variable>
    <out>
      <none><xsl:apply-templates select="$n"/></none>
      <text><xsl:apply-templates select="$n" mode="text"/></text>
      <deep><xsl:apply-templates select="$n" mode="deep"/></deep>
      <shallow><xsl:apply-templates select="$n" mode="shallow"/></shallow>
      <deep-skip><xsl:apply-templates select="$n" mode="deep-skip"/></deep-skip>
      <shallow-skip><xsl:apply-templates select="$n" mode="shallow-skip"/></shallow-skip>
      <typed><xsl:apply-templates select="$n" mode="typed"/></typed>
      <copies>
        <xsl:value-of select="count($deep), $deep is $n, empty($deep/..), name($deep), $deep"/>
        <xsl:text>, </xsl:text>
        <xsl:value-of select="count($shallow), $shallow is $n, empty($shallow/..), name($shallow), $shallow"/>
      </copies>
      <xsl:for-each select="1 to 5">
        <xsl:variable name="mode" select="."/>
        <p mode="{$mode}">
          <xsl:choose>
            <xsl:when test="$mode = 1"><xsl:apply-templates select="$n" mode="p1"/></xsl:when>
            <xsl:when test="$mode = 2"><xsl:apply-templates select="$n" mode="p2"/></xsl:when>
            <xsl:when test="$mode = 3"><xsl:apply-templates select="$n" mode="p3"/></xsl:when>
            <xsl:when test="$mode = 4"><xsl:apply-templates select="$n" mode="p4"/></xsl:when>
            <xsl:otherwise><xsl:apply-templates select="$n" mode="p5"/></xsl:otherwise>
          </xsl:choose>
        </p>
      </xsl:for-each>
      <context><xsl:for-each select="$n"><xsl:call-template name="named"/><xsl:apply-templates/></xsl:for-each></context>
    </out>
  </xsl:template>
  <xsl:template name="named">
    <xsl:context-item as="namespace-node()" use="required"/>
    <xsl:value-of select="."/>
  </xsl:template>
  <!-- the place of each pattern among rules with an explicit priority -->
  <xsl:template match="namespace-node()" mode="p1"><t><xsl:next-match/></t></xsl:template>
  <xsl:template match="namespace::*" mode="p2"><t><xsl:next-match/></t></xsl:template>
  <xsl:template match="namespace::*:p" mode="p3"><t><xsl:next-match/></t></xsl:template>
  <xsl:template match="namespace::p" mode="p4"><t><xsl:next-match/></t></xsl:template>
  <xsl:template match="namespace::*[true()]" mode="p5"><t><xsl:next-match/></t></xsl:template>
  <xsl:template match="." mode="p1 p2 p3 p4 p5" priority="0.6"><a><xsl:next-match/></a></xsl:template>
  <xsl:template match="." mode="p1 p2 p3 p4 p5" priority="0.1"><b><xsl:next-match/></b></xsl:template>
  <xsl:template match="." mode="p1 p2 p3 p4 p5" priority="-0.1"><c><xsl:next-match/></c></xsl:template>
  <xsl:template match="." mode="p1 p2 p3 p4 p5" priority="-0.3"><d><xsl:next-match/></d></xsl:template>
  <xsl:template match="." mode="p1 p2 p3 p4 p5" priority="-0.4"><e><xsl:next-match/></e></xsl:template>
  <xsl:template match="." mode="p1 p2 p3 p4 p5" priority="-0.6"><f><xsl:next-match/></f></xsl:template>
</xsl:stylesheet>
