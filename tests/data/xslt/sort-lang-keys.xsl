<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- lang among several sort keys, on every instruction that sorts, with case-order, data-type, a collation and keys that are no strings -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:variable name="none" select="string(/p/i[1]/@city) || '_1'"/>
<xsl:template match="i"><xsl:value-of select="concat(position(), ., ' ')"/></xsl:template>
<xsl:template match="/">
<r>
  <two><xsl:for-each select="p/i"><xsl:sort select="@city" lang="de" order="descending"/><xsl:sort select="." lang="sv"/><xsl:value-of select="concat(@city, ':', ., ' ')"/></xsl:for-each></two>
  <number><xsl:for-each select="p/i"><xsl:sort select="@n" lang="de" data-type="number"/><xsl:value-of select="concat(@n, ' ')"/></xsl:for-each></number>
  <french-number><xsl:for-each select="p/i"><xsl:sort select="@n" lang="fr" data-type="number"/><xsl:value-of select="concat(@n, ' ')"/></xsl:for-each></french-number>
  <text><xsl:for-each select="10, 9, 2.5"><xsl:sort select="." lang="de" data-type="text"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></text>
  <typed><xsl:for-each select="10, 9, 2.5"><xsl:sort select="." lang="de"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></typed>
  <dates><xsl:for-each select="xs:date('2026-10-02'), xs:date('2025-01-01')"><xsl:sort select="." lang="de"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></dates>
  <uris><xsl:for-each select="xs:anyURI('b'), '&#xE4;', xs:anyURI('B'), 'b', 'a'"><xsl:sort select="." lang="de"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></uris>
  <collation><xsl:for-each select="p/i"><xsl:sort select="." lang="fr" collation="http://www.w3.org/2005/xpath-functions/collation/codepoint"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></collation>
  <empty><xsl:for-each select="p/i"><xsl:sort select="@city[. != 'Ulm']" lang="de"/><xsl:value-of select="concat(@city, ' ')"/></xsl:for-each></empty>
  <empty-text><xsl:for-each select="1, 2, 3"><xsl:sort select="if (. = 1) then () else if (. = 2) then '' else ' '" lang="de" data-type="text"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></empty-text>
  <unchecked><xsl:for-each select="p/i"><xsl:sort select="." lang="{$none}" collation="http://www.w3.org/2005/xpath-functions/collation/codepoint"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></unchecked>
  <upper><xsl:for-each select="p/i"><xsl:sort select="." lang="de" case-order="upper-first"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></upper>
  <lower><xsl:for-each select="p/i"><xsl:sort select="." lang="de" case-order="lower-first"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></lower>
  <danish><xsl:for-each select="p/i"><xsl:sort select="." lang="da"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></danish>
  <danish-lower><xsl:for-each select="p/i"><xsl:sort select="." lang="da" case-order="lower-first"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></danish-lower>
  <default xsl:default-collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"><xsl:for-each select="p/i"><xsl:sort select="." lang="de"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></default>
  <templates><xsl:apply-templates select="p/i"><xsl:sort select="." lang="de"/></xsl:apply-templates></templates>
  <groups><xsl:for-each-group select="p/i" group-by="@city"><xsl:sort select="current-grouping-key()" lang="de"/><xsl:value-of select="concat(current-grouping-key(), count(current-group()), ' ')"/></xsl:for-each-group></groups>
  <perform><xsl:variable name="v" as="xs:string*"><xsl:perform-sort select="p/i/string()"><xsl:sort select="." lang="de"/></xsl:perform-sort></xsl:variable><xsl:value-of select="$v"/></perform>
</r>
</xsl:template>
</xsl:stylesheet>
